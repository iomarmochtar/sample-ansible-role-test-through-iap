# Sample Ansible Role Test Through IAP

This is a sample repository, complementary to my [tutorial blog post](https://medium.com/@iomarmochtar/test-ansible-role-to-internal-gcp-without-direct-access-and-dedicated-ci-runner-d4a6f7ff0a47)

## Requirements

It is recommended to use [mise](https://mise.jdx.dev/getting-started.html) to install and execute the necessary tools. Alternatively, tools can be installed manually; refer to `mise*.toml` for details.

## GCP Resource Provisioning

1. Ensure Tools are Installed

  ```bash
  mise trust
  mise -E tf install
  ```

1. Copy and Configure Terraform Variables

  ```bash
  cp _provisioner/terraform.tfvars_sample _provisioner/terraform.tfvars
  vim _provisioner/terraform.tfvars
  ```

1. Authenticate GCP Account

  ```bash
  gcloud auth application-default login
  ```

1. Create GCP Resources

  ```bash
  mise -E tf run apply
  ```

## Executing Molecule Test

Run the following command to execute the test:

```bash
mise run test
```

**Notes**:

* This command is a shortcut, identical to the one executed in the CI/CD pipeline.
* If running in your own environment, you may need to adjust hardcoded project targets within the Molecule configuration ([sample](./demo-role/molecule/default/molecule.yml)).
* Use the `--auto-destroy` argument to clean up the GCE instance after each test cycle.

### Destroy The Test GCP Resources

```bash
mise -E tf run prov --action=destroy
```
