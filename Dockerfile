FROM toniblyx/prowler:latest

USER root
WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY run_prowler.sh summarize.py entrypoint.sh ./
RUN chmod +x entrypoint.sh run_prowler.sh

ENV BUCKET=prowler-reports-traderverse \
    AWS_REGION=us-east-2 \
    AWS_DEFAULT_REGION=us-east-2

ENTRYPOINT ["./entrypoint.sh"]
