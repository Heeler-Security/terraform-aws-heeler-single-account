## Requirements

- Terraform `>= 1.11.0, < 2.0.0`
- HashiCorp AWS provider `>= 5.0.0, < 7.0.0`

The tested compatibility matrix is:

| Terraform | AWS provider |
|---|---|
| 1.11.0 | 5.0.0 |
| 1.16.1 | 6.63.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 5.0.0, < 7.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_iam_policy.heeler_eks_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy) | resource (not created when `customer_managed_k8s_rbac = true`) |
| [aws_iam_policy.heeler_read_only_policy](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy) | resource |
| [aws_iam_role.heeler](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy_attachment.heeler_eks](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource (not created when `customer_managed_k8s_rbac = true`) |
| [aws_iam_role_policy_attachment.heeler_read_only](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.read_only](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_customer_managed_k8s_rbac"></a> [customer\_managed\_k8s\_rbac](#input\_customer\_managed\_k8s\_rbac) | Set true when Heeler's Kubernetes access comes from the heeler-inventory-reader ClusterRole you apply yourself instead of an AWS-managed EKS access policy (AmazonEKSAdminViewPolicy or AmazonEKSViewPolicy). Heeler then creates no EKS access entry and associates no access policy, so the module creates no HeelerEKS policy. | `bool` | `false` | no |
| <a name="input_external_id"></a> [external\_id](#input\_external\_id) | External Id to use when Heeler assumes the role in the account. | `string` | n/a | yes |
| <a name="input_heeler_eks_policy"></a> [heeler\_eks\_policy](#input\_heeler\_eks\_policy) | The name of the IAM Policy that is used for communication with EKS clusters | `string` | `"HeelerEKS"` | no |
| <a name="input_heeler_policy_name"></a> [heeler\_policy\_name](#input\_heeler\_policy\_name) | The name of the IAM Policy that will be assigned to Heeler roles | `string` | `"Heeler"` | no |
| <a name="input_heeler_security_role_arn"></a> [heeler\_security\_role\_arn](#input\_heeler\_security\_role\_arn) | The production role used by Heeler to assume roles within customer accounts. Override only when instructed by Heeler support. | `string` | `"arn:aws:iam::168777450829:role/prod-1-role"` | no |
| <a name="input_role_name"></a> [role\_name](#input\_role\_name) | The name of the role that Heeler will assume in each account. | `string` | `"heeler-terraform"` | no |

## Outputs

| Name | Description |
|---|---|
| `heeler_role_arn` | IAM role ARN to enter in the Heeler Role ARN field. |

Export it from your root module and retrieve it after apply:

```hcl
module "heeler" {
  source      = "Heeler-Security/heeler-single-account/aws"
  version     = "~> 2.1"
  external_id = "<External ID from the Heeler setup wizard>"
}

output "heeler_role_arn" {
  value = module.heeler.heeler_role_arn
}
```

```bash
terraform output -raw heeler_role_arn
```

## Permissions

The role gets three policies:

1. `ReadOnlyAccess`.
2. `Heeler`, which explicitly denies the reads `ReadOnlyAccess` grants that return stored customer payload or credentials (object bodies and versions, table items, stream records, queue and archived email messages, media, health and genomic records, Windows passwords and identity tokens), and allows `elasticloadbalancing:GetLoadBalancerWebACL`, `lambda:GetFunction` and `ssm:SendCommand`. `ssm:SendCommand` is used only for EC2 workload analysis.
3. `HeelerEKS`, which lets Heeler create its own EKS access entry and associate `AmazonEKSAdminViewPolicy` or `AmazonEKSViewPolicy` with it. Set `customer_managed_k8s_rbac = true` if you grant Heeler cluster access with the `heeler-inventory-reader` ClusterRole instead; the module then creates no `HeelerEKS` policy.

## Customer-managed Kubernetes RBAC

By default Heeler creates an EKS access entry for this role and associates `AmazonEKSAdminViewPolicy` with it. That policy also grants read on Kubernetes Secrets, which Heeler never calls. You can instead grant cluster access yourself with the `heeler-inventory-reader` ClusterRole, which Heeler support provides.

`customer_managed_k8s_rbac = true` changes only this role's IAM permissions: the module stops creating `HeelerEKS`, so the role can no longer create access entries or associate access policies. It does not change anything in your clusters or in Heeler. Switch every cluster first, then set the flag:

1. In Heeler, set the Kubernetes access default of this AWS connection to **Your ClusterRole**, and set any cluster pinned to an AWS policy to **Follow the cloud connection** or **A ClusterRole you manage**. Until then, on clusters that use access entries, Heeler keeps trying to create its own access entry and associate a policy, and fails once `HeelerEKS` is gone.
2. On each cluster, map the role to the `heeler-readers` Kubernetes group (through its access entry, or `aws-auth` on a ConfigMap-only cluster) and apply the complete `heeler-inventory-reader` manifest (ClusterRole and binding) that Heeler support supplies for your Heeler version. Keep any groups and username the access entry already has. Confirm that `heeler-readers` can read the cluster before you go on.
3. Remove `AmazonEKSAdminViewPolicy` and `AmazonEKSViewPolicy` from the role's access entry on each cluster where they are associated. Associating a policy never removes another, and the role keeps whatever is associated until you remove it. Then check that the role has no other Kubernetes grant that reads Secrets, for example a RoleBinding on one of the groups or the username you kept, and remove any you did not intend.
4. Once Heeler's inventory of every cluster works through the ClusterRole, set `customer_managed_k8s_rbac = true` and apply.

## Upgrade from 2.0.0 to 2.1.0

No input changes are required. The `Heeler` policy is updated in place: it now denies 70 reads that return stored customer payload or credentials, and allows `elasticloadbalancing:GetLoadBalancerWebACL`. The old `kinesis:Get*` deny is narrowed to `kinesis:GetRecords` and `kinesis:GetShardIterator`, so Kinesis configuration reads such as `kinesis:GetResourcePolicy` are allowed again. `HeelerEKS` is updated in place with `eks:ListAssociatedAccessPolicies` and `AmazonEKSViewPolicy`. `moved` blocks carry the existing `HeelerEKS` policy and attachment to their new addresses, so the plan shows no destroy. Setting `customer_managed_k8s_rbac = true` on an existing deployment detaches and deletes `HeelerEKS`.

## Upgrade from 1.0.0 to 2.0.0

This attachment-ownership migration and its higher Terraform/provider minimums require the `2.0.0` major release. Keep Terraform and the AWS provider within the supported ranges above. Run `terraform init -upgrade`, review `terraform plan`, apply, and require a clean second plan. The module now manages all three policies with dedicated role-policy attachment resources. Its state transition preserves the legacy EKS attachment instead of detaching it during upgrade.

The `external_id` input must exactly match the value generated in the Heeler setup wizard. It is a confused-deputy binding used in the role trust policy, not a conventional authentication secret.

The module defaults `heeler_security_role_arn` to Heeler's production role. Override it only when Heeler support provides a different role ARN.

## Validate the module

```bash
terraform fmt -check -recursive
terraform init
./tests/assert-clean-second-plan.sh
```
