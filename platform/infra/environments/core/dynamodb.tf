resource "aws_dynamodb_table" "governor" {
  name         = "dark-factory-governor"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "governor_id" # app_id + window, composed by the caller

  attribute {
    name = "governor_id"
    type = "S"
  }

  attribute {
    name = "app_id"
    type = "S"
  }

  attribute {
    name = "window_start"
    type = "S"
  }

  # DynamoDB's begins_with condition only works on a sort key, not a hash
  # key — a plain Query for "this app's current/latest window" against
  # governor_id alone isn't possible without this index. The governor
  # Lambda (platform/infra/lambdas/governor/handler.py) queries this GSI,
  # sorted descending by window_start, to find the latest item for an app
  # without needing to precompute/guess the window boundary itself.
  global_secondary_index {
    name            = "by-app"
    hash_key        = "app_id"
    range_key       = "window_start"
    projection_type = "ALL"
  }
}

resource "aws_dynamodb_table" "parked_tasks" {
  name         = "dark-factory-parked-tasks"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "task_id"

  attribute {
    name = "task_id"
    type = "S"
  }

  attribute {
    name = "app_id"
    type = "S"
  }

  global_secondary_index {
    name            = "by-app"
    hash_key        = "app_id"
    projection_type = "ALL"
  }
}
