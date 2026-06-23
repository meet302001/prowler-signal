FROM python:3.12-slim

WORKDIR /app

RUN apt-get update && apt-get install -y --no-install-recommends \
        unzip curl ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# AWS CLI v2 (the scripts use `aws ssm` and `aws s3`)
RUN curl -s "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o awscliv2.zip \
    && unzip -q awscliv2.zip \
    && ./aws/install \
    && rm -rf awscliv2.zip aws

# Prowler + summarizer deps (all land on /usr/local/bin)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY run_prowler.sh summarize.py entrypoint.sh ./
RUN chmod +x entrypoint.sh run_prowler.sh

ENV BUCKET=prowler-reports-traderverse \
    AWS_REGION=us-east-2 \
    AWS_DEFAULT_REGION=us-east-2

ENTRYPOINT ["./entrypoint.sh"]
