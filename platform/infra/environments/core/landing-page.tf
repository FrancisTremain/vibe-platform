# Phase 8. Served at "status.<domain_name>" rather than the bare apex,
# since the apex is already the ALB's alias record (alb.tf/acm-route53.tf)
# — CloudFront and the ALB can't both own the same DNS name.
#
# CloudFront requires its viewer certificate in us-east-1 regardless of
# where the distribution's origin lives — an AWS platform constraint, not
# a design choice — hence the second provider alias below.

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = {
      Project = "dark-factory"
    }
  }
}

resource "aws_acm_certificate" "landing" {
  provider          = aws.us_east_1
  domain_name       = "status.${var.domain_name}"
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "landing_cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.landing.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      type   = dvo.resource_record_type
      record = dvo.resource_record_value
    }
  }

  zone_id         = local.zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 60
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "landing" {
  provider                = aws.us_east_1
  certificate_arn         = aws_acm_certificate.landing.arn
  validation_record_fqdns = [for r in aws_route53_record.landing_cert_validation : r.fqdn]
}

resource "aws_s3_bucket" "landing" {
  bucket = "dark-factory-landing-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket_public_access_block" "landing" {
  bucket                  = aws_s3_bucket.landing.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_cloudfront_origin_access_control" "landing" {
  name                              = "dark-factory-landing"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_s3_bucket_policy" "landing" {
  bucket = aws_s3_bucket.landing.id
  policy = data.aws_iam_policy_document.landing_cloudfront_read.json
}

data "aws_iam_policy_document" "landing_cloudfront_read" {
  statement {
    sid       = "AllowCloudFrontOAC"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.landing.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.landing.arn]
    }
  }
}

resource "aws_cloudfront_distribution" "landing" {
  enabled             = true
  default_root_object = "index.html"
  aliases             = ["status.${var.domain_name}"]

  origin {
    domain_name              = aws_s3_bucket.landing.bucket_regional_domain_name
    origin_id                = "landing-s3"
    origin_access_control_id = aws_cloudfront_origin_access_control.landing.id
  }

  default_cache_behavior {
    target_origin_id       = "landing-s3"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    min_ttl     = 0
    default_ttl = 3600
    max_ttl     = 86400
  }

  # deploy footnotes must never serve stale-cached data — "X minutes ago"
  # has to reflect the real deployed_at, not a cached one.
  ordered_cache_behavior {
    path_pattern           = "/deploys/*"
    target_origin_id       = "landing-s3"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    min_ttl     = 0
    default_ttl = 0
    max_ttl     = 0
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.landing.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }
}

resource "aws_route53_record" "landing_alias" {
  zone_id = local.zone_id
  name    = "status.${var.domain_name}"
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.landing.domain_name
    zone_id                = aws_cloudfront_distribution.landing.hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_s3_object" "landing_index" {
  bucket       = aws_s3_bucket.landing.id
  key          = "index.html"
  source       = "${path.module}/landing-page/index.html"
  etag         = filemd5("${path.module}/landing-page/index.html")
  content_type = "text/html"
}

# Seeded empty — apps append themselves here as part of onboarding, which
# isn't automated yet. See
# platform/knowledge/open-questions/phase8-deploy-writer.md for what's
# still missing (the CodeDeploy lifecycle hook that actually writes
# deploys/<app>.json on every bake-confirmed deploy).
resource "aws_s3_object" "landing_manifest" {
  bucket       = aws_s3_bucket.landing.id
  key          = "deploys/manifest.json"
  content      = jsonencode([])
  content_type = "application/json"

  lifecycle {
    ignore_changes = [content] # apps update this themselves once onboarding writes to it
  }
}
