# Prowler CSPM — Traderverse

Automated Cloud Security Posture Management. A Dockerized [Prowler](https://github.com/prowler-cloud/prowler)
scan runs daily, an OpenAI agent summarizes only the **critical** findings, and the
HTML report plus AI summary are pushed to a version-enabled S3 bucket.

## Architecture

```
EC2 (monitoring server, has instance role)
   └─ Docker container (this repo)
        1. Pull devops-readonly keys + OpenAI key from SSM Parameter Store
        2. Run Prowler scan  -> HTML + JSON (OCSF) output
        3. summarize.py reads JSON, filters CRITICAL, asks OpenAI for a summary
        4. Upload HTML report + AI summary -> s3://prowler-reports-traderverse (versioned)
   └─ cron on host fires the container daily at 06:00 America/New_York
```

## Files

| File | Purpose |
|------|---------|
| `Dockerfile` | Image built on the official Prowler image + Python deps |
| `entrypoint.sh` | Fetches secrets from SSM, then runs the scan |
| `run_prowler.sh` | Runs Prowler, calls summarizer, uploads to S3 |
| `summarize.py` | Filters CRITICAL findings and summarizes via OpenAI |
| `requirements.txt` | Python deps (`boto3`, `openai`) |

## Prerequisites

- An EC2 monitoring server with Docker installed.
- SSM Parameter Store SecureString parameters:
  - `/prowler/devops_readonly_access_key_id`
  - `/prowler/devops_readonly_secret_access_key`
  - `/prowler/openai_api_key`
- A version-enabled S3 bucket: `prowler-reports-traderverse`.
- The **EC2 instance role** must allow:
  - `ssm:GetParameter` on `arn:aws:ssm:*:*:parameter/prowler/*`
  - `kms:Decrypt` (for the SecureString KMS key)
  - `s3:PutObject` on `arn:aws:s3:::prowler-reports-traderverse/*`

> The container reads credentials from SSM using the EC2 instance role (via IMDS),
> then uses the fetched `devops-readonly` keys for the actual Prowler scan. No
> long-lived keys are baked into the image.

## Build & run on EC2

```bash
git clone https://github.com/<you>/prowler-cspm.git
cd prowler-cspm
docker build -t prowler-cspm .

# One-off test run. Resource limits protect co-located workloads (e.g. Prometheus)
# from being starved/OOM-killed during the scan.
docker run --rm \
  --memory=1g --memory-swap=2g \
  --cpus=1.0 \
  prowler-cspm
```

> The scan is scoped to `us-east-2` (see `run_prowler.sh`) to keep memory and AWS
> API/network load low when running alongside other services.

## Schedule daily at 6 AM EST

`EST` is UTC-5, but New York observes EDT (UTC-4) for part of the year. Set the
instance timezone once, then use a plain cron entry:

```bash
sudo timedatectl set-timezone America/New_York
crontab -e
# Run every day at 06:00 local time, with resource caps so the scan can't starve Prometheus
0 6 * * * docker run --rm --memory=1g --memory-swap=2g --cpus=1.0 prowler-cspm >> /var/log/prowler.log 2>&1
```

## Creating the private GitHub repo (UI)

1. github.com → **+** → **New repository**.
2. Name: `prowler-cspm`, visibility: **Private**.
3. Create, then **Add file → Upload files** and drag in this folder's contents.
4. **Commit changes** to `main`.

## Notes

- Prowler's OCSF JSON field names vary slightly by version. Verify the keys used in
  `summarize.py` (`severity`, `finding_info.title`, etc.) against a real output file.
- Add an S3 lifecycle rule to expire old non-current versions so storage doesn't
  grow unbounded.
- Consider attaching `ReadOnlyAccess` + `SecurityAudit` directly to the EC2 instance
  role to drop the `devops-readonly` access keys entirely.
