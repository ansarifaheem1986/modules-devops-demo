mock_provider "azurerm" {}

run "creates_dev_resource_group" {
  command = plan

  variables {
    pep_defaults = {
      app_prefix      = "devops-demo"
      project_code    = "DEVOPS-DEMO"
      environment     = "dev"
      subscription_id = "00000000-0000-0000-0000-000000000000"
      resource_groups = {
        default = "IACC-Devops-dev-rg-01"
      }
      tags = {
        application = "devops-demo"
      }
    }

    resource_group_settings = {
      "IACC-Devops-dev-rg-01" = {
        create   = true
        location = "eastus"
        tags     = {}
      }
    }
  }

  assert {
    condition     = output.resource_group_name == "IACC-Devops-dev-rg-01"
    error_message = "The devops-demo root must expose its configured dev resource group."
  }

  assert {
    condition     = output.resource_group_location == "eastus"
    error_message = "The devops-demo root must expose its configured resource group location."
  }
}
