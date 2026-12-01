# TFLint configuration: catches errors `terraform validate` cannot see
# (deprecated syntax, unused declarations, naming conventions, AWS-specific mistakes).
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
