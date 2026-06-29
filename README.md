# prowler-signal

**Cut the noise from Prowler. Surface only what matters.**

[Prowler](https://github.com/prowler-cloud/prowler) generates thousands of findings
per scan — far too many for a team to act on. `prowler-signal` runs Prowler on a
schedule, uses **AI to distill only the CRITICAL findings** into a concise,
prioritized summary, and (roadmap) **delivers that digest to Slack** so engineers
see signal instead of noise.

## Why

- A single Prowler scan can emit **thousands** of findings across dozens of frameworks.
- Most are low/medium severity or informational — the important ones get buried.
- `prowler-signal` filters to **CRITICAL** findings and has an LLM group them by
  theme with prioritized remediation steps, turning a firehose into a short brief.

## How it works

```
EC2 (monitoring server, has instance role)
   └─ Docker container (this repo)
        1. Pull devops-readonly keys + OpenAI key from SSM Parameter Store
        2. Run Prowler scan (scoped to us-east-2) -> HTML + JSON (OCSF) output
        3. summarize.py streams the OCSF JSON, keeps only CRITICAL findings,
           and asks OpenAI for a prioritized summary
        4. Upload HTML report + AI summary -> s3://<your-reports-bucket> (versioned)
        5. (roadmap) Post the critical digest to Slack
   └─ cron on host fires the container daily at 06:00 America/New_York
```

## Status & roadmap

| Capability | Status |
|------------|--------|
| Scheduled Dockerized Prowler scan | Done |
| AI summary of **only CRITICAL** findings (noise reduction) | Done |
| HTML report + summary to versioned S3 | Done |
| **Slack delivery** of the critical digest | Planned (next) |
| **AWS Bedrock** for compliance analysis (framework mapping, gap summaries) | Future |

> **Goal:** the primary objective of this project is noise reduction — only critical
> alerts, summarized by AI, pushed to Slack.
> **Future:** replace/augment the OpenAI summarizer with **AWS Bedrock** to drive
> compliance reporting (e.g. CIS / PCI / SOC2 gap analysis) natively within AWS.

## Files

| File | Purpose |
|------|---------|
| `Dockerfile` | Clean `python:3.12-slim` image with AWS CLI v2 + Prowler |
| `entrypoint.sh` | Fetches secrets from SSM via the instance role, then runs the scan |
| `run_prowler.sh` | Runs Prowler, uploads the HTML report, summarizes, uploads the summary |
| `summarize.py` | Streams OCSF JSON, filters CRITICAL, summarizes via OpenAI |
| `requirements.txt` | Python deps (`prowler`, `openai`, `ijson`) |

## Identity model

Two AWS identities are used deliberately:

- **EC2 instance role** — reads the SSM parameters (bootstrap), decrypts them, and
  performs the **S3 upload**. It is the default identity inside the container.
- **`devops-readonly` user** — read-only keys (stored in SSM) used **only** for the
  Prowler scan itself, scoped to that single command so the upload/SSM calls keep
  using the instance role.

This keeps `devops-readonly` genuinely read-only and avoids baking long-lived keys
into the image.

## Prerequisites

- An EC2 monitoring server with Docker installed.
- SSM Parameter Store SecureString parameters (in `us-east-2`):
  - `/prowler/devops_readonly_access_key_id`
  - `/prowler/devops_readonly_secret_access_key`
  - `/prowler/openai_api_key`
- A version-enabled S3 bucket of your choosing. Set its name via the `BUCKET`
  environment variable (defaults to `your-reports-bucket` in the `Dockerfile`;
  override at build time or with `docker run -e BUCKET=...`).
- The **EC2 instance role** must allow:
  - `ssm:GetParameter` on `arn:aws:ssm:*:*:parameter/prowler/*`
  - `kms:Decrypt` (for the SecureString KMS key)
  - `s3:PutObject` on `arn:aws:s3:::<your-reports-bucket>/*`
  - `s3:ListBucket` on `arn:aws:s3:::<your-reports-bucket>` (optional, for CLI verification)

## Build & run on EC2

```bash
git clone git@github.com:meet302001/prowler-signal.git
cd prowler-signal
docker build -t prowler-signal .

# One-off run. Resource limits protect co-located workloads (e.g. Prometheus)
# from being starved/OOM-killed during the scan.
docker run --rm \
  --memory=1g --memory-swap=2g --cpus=1.0 \
  prowler-signal
```

> The scan is scoped to `us-east-2` (see `run_prowler.sh`) to keep memory and AWS
> API/network load low when running alongside other services. Prowler exits non-zero
> when it finds failing checks — `run_prowler.sh` tolerates this and still uploads.

## Schedule daily at 6 AM EST

`EST` is UTC-5, but New York observes EDT (UTC-4) for part of the year. Set the
instance timezone once, then use a plain cron entry:

```bash
sudo timedatectl set-timezone America/New_York
crontab -e
# Run every day at 06:00 local time, with resource caps so the scan can't starve Prometheus
0 6 * * * docker run --rm --memory=1g --memory-swap=2g --cpus=1.0 prowler-signal >> /var/log/prowler.log 2>&1
```

## Notes

- Prowler's OCSF JSON field names vary slightly by version. Verify the keys used in
  `summarize.py` (`severity`, `finding_info.title`, etc.) against a real output file.
- `summarize.py` streams the (large) OCSF file with `ijson` to stay within the
  container memory cap.
- Add an S3 lifecycle rule to expire old non-current versions so storage doesn't
  grow unbounded.
