resource "aws_dynamodb_table" "governor" {
  name         = "dark-factory-governor"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "governor_id" # app_id + window, composed by the caller

  attribute {
    name = "governor_id"
    type = "S"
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
