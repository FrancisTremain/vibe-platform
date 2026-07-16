resource "aws_codeartifact_domain" "platform" {
  domain = "platform"
}

resource "aws_codeartifact_repository" "npm_upstream" {
  repository = "npm-store"
  domain     = aws_codeartifact_domain.platform.domain

  external_connections {
    external_connection_name = "public:npmjs"
  }
}

resource "aws_codeartifact_repository" "pypi_upstream" {
  repository = "pypi-store"
  domain     = aws_codeartifact_domain.platform.domain

  external_connections {
    external_connection_name = "public:pypi"
  }
}
