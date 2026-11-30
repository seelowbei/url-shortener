# Shared by staging-start.sh and staging-stop.sh (sourced, run from infra/).
# An interrupted `pulumi up` can leave Pulumi's recorded VM state different from AWS's, so both
# scripts check AWS directly. Don't use `pulumi refresh` / `up --refresh` for this: a stopped VM has
# no public IP, so a refresh reads associatePublicIpAddress as false and can plan to REPLACE the VM.

export AWS_PAGER="" # the pager would hold the script until a key is pressed

instance_id=$(pulumi stack output instanceId -s staging)
aws_profile=$(pulumi config get aws:profile -s staging)
aws_region=$(pulumi config get aws:region -s staging)

ec2() {
  aws ec2 "$@" --profile "$aws_profile" --region "$aws_region" --instance-ids "$instance_id"
}

vm_state() {
  ec2 describe-instances --query 'Reservations[0].Instances[0].State.Name' --output text
}
