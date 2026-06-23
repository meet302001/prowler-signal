#!/usr/bin/env bash
set -euo pipefail

# All AWS calls in THIS script use the EC2 instance role (via IMDS) — we never
# export AWS_ACCESS_KEY_ID here, so the role stays the default identity for
# SSM (below) and the S3 upload (in run_prowler.sh).
# The instance role must allow ssm:GetParameter on /prowler/*, kms:Decrypt,
# and s3:PutObject on the reports bucket.
DEVOPS_ACCESS_KEY_ID=$(aws ssm get-parameter --name /prowler/devops_readonly_access_key_id --with-decryption --query Parameter.Value --output text)
DEVOPS_SECRET_ACCESS_KEY=$(aws ssm get-parameter --name /prowler/devops_readonly_secret_access_key --with-decryption --query Parameter.Value --output text)
OPENAI_KEY=$(aws ssm get-parameter --name /prowler/openai_api_key --with-decryption --query Parameter.Value --output text)

# Scan creds are exported under custom names so they do NOT override the instance
# role; run_prowler.sh applies them only to the Prowler command itself.
export DEVOPS_ACCESS_KEY_ID DEVOPS_SECRET_ACCESS_KEY
export OPENAI_API_KEY="$OPENAI_KEY"

./run_prowler.sh
