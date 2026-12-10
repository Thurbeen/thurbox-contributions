import datetime as dt
import json
import os
import random
import sys

forge, config = sys.argv[1], sys.argv[2]
today = dt.date.today()
rng = random.Random(7)


def write(value, *parts):
    path = os.path.join(forge, *parts)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(value, f)


def day(back):
    return (today - dt.timedelta(days=back)).isoformat()


calendar = {}
for back in range(366):
    if rng.random() < 0.6:
        calendar[day(back)] = rng.choice([1, 2, 3, 5, 8, 12, 20, 35, 60])
calendar.update({day(3): 520, day(40): 230, day(90): 140, day(1): 75, day(0): 14})
year = sum(calendar.values())
kinds = {"prs": year // 4, "reviews": year // 9, "issues": year // 18, "repos": 6, "private": year // 12}
kinds["commits"] = year - sum(kinds.values())
write({"accounts": ["octocat", "hubot"]}, "gh", "state.json")
kind_days = {}
for back in range(30):
    n = calendar.get(day(back), 0)
    if n:
        split = {"prs": n // 4, "reviews": n // 9, "issues": n // 18}
        split["commits"] = n - sum(split.values())
        kind_days[day(back)] = {k: v for k, v in split.items() if v}
write({"days": calendar, "kinds": kinds, "kind_days": kind_days}, "gh", "calendar-octocat.json")
write({"days": {}}, "gh", "calendar-hubot.json")
search = [{"number": n, "created_at": f"{day(n * 9)}T12:00:00Z"} for n in range(12)]
for item in search[::3]:
    item["pull_request"] = {}
write(search, "gh", "search-hubot.json")

events = []
for back in range(365, -1, -1):
    for k in range(rng.choice([0, 0, 1, 2, 4, 9])):
        events.append(
            {
                "id": len(events),
                "action_name": rng.choice(["pushed to", "commented on", "opened"]),
                "target_type": "MergeRequest",
                "push_data": {"commit_count": 1},
                "created_at": f"{day(back)}T{10 + k:02d}:00:00.000Z",
            }
        )
for event in events[::5]:
    if event["action_name"] == "opened":
        event["action_name"] = "approved"
write({"id": 1, "username": "ada"}, "glab", "gitlab.example.com", "user.json")
write(events, "glab", "gitlab.example.com", "events.json")

os.makedirs(os.path.dirname(config), exist_ok=True)
with open(config, "w") as f:
    f.write(
        "scale = [1, 10, 50, 100, 200, 500]\n"
        f'view = "{os.environ.get("VIEW", "detailed")}"\n'
        f'period = "{os.environ.get("PERIOD", "12mo")}"\n\n'
        '[github]\naccounts = "all"\n\n'
        '[[gitlab]]\nname = "work"\nhost = "gitlab.example.com"\n'
    )
