# environments/apps/

One directory per app, e.g. `environments/apps/widget-tracker/`, each
calling `modules/app-blue-green` with its own `terraform.tfstate` key
(`apps/<name>/terraform.tfstate`) and its own `listener_rule_priority_base`.

`_example/` is the copy-this-directory template — never applied for real
(its own `key = "apps/_example/terraform.tfstate"` exists only so it
validates cleanly as its own root module).
