"""Summarize Prowler CRITICAL findings using OpenAI.

Usage:
    python3 summarize.py <ocsf_json_path> <output_markdown_path>

Reads Prowler's OCSF JSON output, keeps only failed CRITICAL findings,
and asks OpenAI to produce a prioritized, human-readable summary.
"""
import json
import sys

from openai import OpenAI


def load_criticals(findings_path: str) -> list[dict]:
    with open(findings_path) as f:
        data = json.load(f)

    return [
        x
        for x in data
        if str(x.get("severity", "")).lower() == "critical"
        and str(x.get("status_code", x.get("status", ""))).lower()
        in ("fail", "failed", "")
    ]


def slim_findings(criticals: list[dict]) -> list[dict]:
    """Keep only the fields that matter so the prompt stays small."""
    slim = []
    for c in criticals:
        resources = c.get("resources") or []
        resource_uid = resources[0].get("uid") if resources else c.get("resource_uid")
        slim.append(
            {
                "title": (c.get("finding_info") or {}).get("title") or c.get("check_title"),
                "resource": resource_uid,
                "region": (c.get("cloud") or {}).get("region") or c.get("region"),
                "risk": c.get("risk_details") or c.get("description"),
            }
        )
    return slim


def main(findings_path: str, out_path: str) -> None:
    criticals = load_criticals(findings_path)

    if not criticals:
        with open(out_path, "w") as f:
            f.write("# Prowler Critical Findings\n\nNo critical findings detected.\n")
        return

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
            {
                "role": "user",
                "content": json.dumps(slim_findings(criticals), default=str),
            },
        ],
    )

    with open(out_path, "w") as f:
        f.write(f"# Prowler Critical Findings ({len(criticals)})\n\n")
        f.write(resp.choices[0].message.content)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
