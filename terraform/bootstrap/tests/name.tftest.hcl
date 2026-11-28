mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
}

run "reject_sthree" {
  command = plan

  variables {
    name = "sthree"
  }

  expect_failures = [var.name]
}

run "reject_sthree_prefix" {
  command = plan

  variables {
    name = "sthree-example"
  }

  expect_failures = [var.name]
}

run "reject_amzn_s3_demo" {
  command = plan

  variables {
    name = "amzn-s3-demo"
  }

  expect_failures = [var.name]
}

run "reject_amzn_s3_demo_prefix" {
  command = plan

  variables {
    name = "amzn-s3-demo-example"
  }

  expect_failures = [var.name]
}

run "allow_similar_sthree_name" {
  command = plan

  variables {
    name = "sthreeish"
  }
}

run "allow_similar_amzn_name" {
  command = plan

  variables {
    name = "amzn-s3-democracy"
  }
}

run "allow_default_name" {
  command = plan
}
