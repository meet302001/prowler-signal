#!/usr/bin/env bash
set -euo pipefail

# Fetch all secrets from SSM FIRST, using the EC2 instance role (via IMDS).
# We must not export AWS_ACCESS_KEY_ID before fetching the secret key, otherwise
# the AWS CLI sees a partial credential in the env and stops using the role.
# The instance role must allow ssm:GetParameter on /prowler/* and kms:Decrypt.
ACCESS_KEY_ID=$(aws ssm get-parameter --name /prowler/devops_readonly_access_key_id --with-decryption --query Parameter.Value --output text)
SECRET_ACCESS_KEY=$(aws ssm get-parameter --name /prowler/devops_readonly_secret_access_key --with-decryption --query Parameter.Value --output text)
OPENAI_KEY=$(aws ssm get-parameter --name /prowler/openai_api_key --with-decryption --query Parameter.Value --output text)

# Now switch to the devops-readonly user for the scan + upload.
export AWS_ACCESS_KEY_ID="$ACCESS_KEY_ID"
export AWS_SECRET_ACCESS_KEY="$SECRET_ACCESS_KEY"
export OPENAI_API_KEY="$OPENAI_KEY"

./run_prowler.sh
