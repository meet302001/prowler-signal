"""Summarize Prowler CRITICAL findings using OpenAI.

Usage:
    python3 summarize.py <ocsf_json_path> <output_markdown_path>

Streams the (potentially very large) OCSF JSON array with ijson so it never loads
the whole file into memory, keeps only failed CRITICAL findings, and asks OpenAI
to produce a prioritized, human-readable summary.
"""
import json
import sys

import ijson
from openai import OpenAI

# Cap how many findings we send to the model to keep the prompt bounded.
MAX_FINDINGS = 80


def load_criticals(findings_path: str) -> list[dict]:
    criticals: list[dict] = []
    with open(findings_path, "rb") as f:
        for obj in ijson.items(f, "item"):
            severity = str(obj.get("severity", "")).lower()
            status = str(obj.get("status_code", obj.get("status", ""))).lower()
            if severity != "critical":
                continue
            if status not in ("fail", "failed", ""):
                continue

            resources = obj.get("resources") or []
            resource_uid = resources[0].get("uid") if resources else obj.get("resource_uid")
            criticals.append(
                {
                    "title": (obj.get("finding_info") or {}).get("title") or obj.get("check_title"),
                    "resource": resource_uid,
                    "region": (obj.get("cloud") or {}).get("region") or obj.get("region"),
                    "risk": obj.get("risk_details") or obj.get("description"),
                }
            )
    return criticals


def main(findings_path: str, out_path: str) -> None:
    criticals = load_criticals(findings_path)
    total = len(criticals)

    if total == 0:
        with open(out_path, "w") as f:
            f.write("# Prowler Critical Findings\n\nNo critical findings detected.\n")
        return

    sample = criticals[:MAX_FINDINGS]

    client = OpenAI()  # reads OPENAI_API_KEY from environment
    resp = client.chat.completions.create(
        model="gpt-4o-mini",
        messages=[
            {
                "role": "system",
                "content": (
                    "You are a cloud security analyst. Summarize critical CSPM "
                    "findings for a DevOps team. Be concise, group by theme, and "
                    "give prioritized remediation steps."
                ),
            },
            {"role": "user", "content": json.dumps(sample, default=str)},
        ],
    )

    with open(out_path, "w") as f:
        f.write(f"# Prowler Critical Findings ({total})\n\n")
        if total > MAX_FINDINGS:
            f.write(f"_Showing AI analysis of the first {MAX_FINDINGS} of {total} critical findings._\n\n")
        f.write(resp.choices[0].message.content)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
