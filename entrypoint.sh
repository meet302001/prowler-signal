#!/usr/bin/env bash
set -euo pipefail

# Fetch credentials from SSM Parameter Store (decrypts SecureString values).
# The EC2 instance role must allow ssm:GetParameter on /prowler/* and kms:Decrypt.
export AWS_ACCESS_KEY_ID=$(aws ssm get-parameter --name /prowler/devops_readonly_access_key_id --with-decryption --query Parameter.Value --output text)
export AWS_SECRET_ACCESS_KEY=$(aws ssm get-parameter --name /prowler/devops_readonly_secret_access_key --with-decryption --query Parameter.Value --output text)
export OPENAI_API_KEY=$(aws ssm get-parameter --name /prowler/openai_api_key --with-decryption --query Parameter.Value --output text)

./run_prowler.sh
