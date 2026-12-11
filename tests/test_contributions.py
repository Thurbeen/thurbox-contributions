import datetime as dt
import importlib.machinery
import importlib.util
import json
import os
import shutil
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
FIXTURES = os.path.join(HERE, "fixtures")
TODAY = dt.date(2026, 3, 10)
HOST = "gitlab.example.com"


def load_helper():
    path = os.path.join(ROOT, "bin", "contributions")
    loader = importlib.machinery.SourceFileLoader("contributions", path)
    spec = importlib.util.spec_from_loader("contributions", loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


def fixture(name):
    with open(os.path.join(FIXTURES, name)) as f:
        return json.load(f)


class Forge(unittest.TestCase):
    def setUp(self):
        self.c = load_helper()
        self.c.today = lambda: TODAY
        self.c.pause = lambda _s: None
        self.root = tempfile.mkdtemp(prefix="contrib-")
        self.forge = os.path.join(self.root, "forge")
        bindir = os.path.join(self.root, "bin")
        os.makedirs(bindir)
        for tool in ("gh", "glab"):
            os.symlink(os.path.join(HERE, "fakes", "forge"), os.path.join(bindir, tool))
        self.saved = {
            k: os.environ.get(k) for k in ("PATH", "FAKE_FORGE", "XDG_CACHE_HOME", "TZ", "GH_TOKEN")
        }
        os.environ.update(
            PATH=bindir + os.pathsep + os.environ["PATH"],
            FAKE_FORGE=self.forge,
            XDG_CACHE_HOME=os.path.join(self.root, "cache"),
            TZ="UTC",
        )
        os.environ.pop("GH_TOKEN", None)
        time.tzset()
        self.gitlab(HOST, fixture("gitlab-events.json"))
        self.github(accounts=["octocat"], calendars={"octocat": fixture("github-calendar.json")})

    def tearDown(self):
        for k, v in self.saved.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        time.tzset()
        shutil.rmtree(self.root)

    def write(self, value, *parts):
        path = os.path.join(self.forge, *parts)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            json.dump(value, f)

    def gitlab(self, host, events):
        self.write(fixture("gitlab-user.json"), "glab", host, "user.json")
        self.write(events, "glab", host, "events.json")

    def github(self, accounts, calendars=None, searches=None, broken=(), failed=()):
        self.write({"accounts": accounts, "broken": list(broken), "failed": list(failed)}, "gh", "state.json")
        for login, cal in (calendars or {}).items():
            self.write(cal, "gh", f"calendar-{login}.json")
        for login, items in (searches or {}).items():
            self.write(items, "gh", f"search-{login}.json")

    def calls(self, prefix):
        try:
            with open(os.path.join(self.forge, "calls.log")) as f:
                return [line for line in f.read().splitlines() if line.startswith(prefix)]
        except FileNotFoundError:
            return []

    def config(self, **raw):
        return self.c.parse_config(raw)


class DayBucketing(Forge):
    def test_a_timestamp_lands_on_the_local_day(self):
        cases = [
            ("UTC", "2026-03-09T23:30:00.000Z", "2026-03-09"),
            ("Asia/Tokyo", "2026-03-09T23:30:00.000Z", "2026-03-10"),
            ("America/Los_Angeles", "2026-03-10T06:30:00Z", "2026-03-09"),
            ("Europe/Paris", "2026-03-10T09:00:00+09:00", "2026-03-10"),
        ]
        for tz, stamp, day in cases:
            os.environ["TZ"] = tz
            time.tzset()
            self.assertEqual(self.c.local_day(stamp), day, (tz, stamp))

    def test_gitlab_counts_follow_the_time_zone(self):
        os.environ["TZ"] = "Asia/Tokyo"
        time.tzset()
        _, days, _ = self.c.gitlab_counts(HOST, dt.date(2026, 3, 1))
        self.assertEqual(days, {"2026-03-08": 1, "2026-03-10": 3})

    def test_only_contributions_count(self):
        _, days, _ = self.c.gitlab_counts(HOST, dt.date(2025, 1, 1))
        self.assertEqual(
            days,
            {"2025-03-05": 1, "2026-01-15": 1, "2026-03-08": 1, "2026-03-09": 1, "2026-03-10": 2},
        )


class Paging(Forge):
    def test_gitlab_reads_every_page_until_an_empty_one(self):
        self.c.PER_PAGE = 2
        user, days, _ = self.c.gitlab_counts(HOST, dt.date(2025, 1, 1))
        self.assertEqual(user, "ada")
        self.assertEqual(sum(days.values()), 6)
        pages = [line.split("&page=")[1].split("&")[0] for line in self.calls("glab") if "events" in line]
        self.assertEqual(pages, ["1", "2", "3", "4", "5", "6"])

    def test_gitlab_refuses_more_than_the_page_cap(self):
        self.c.PER_PAGE, self.c.MAX_PAGES = 1, 3
        with self.assertRaisesRegex(RuntimeError, "over 3 events"):
            self.c.gitlab_counts(HOST, dt.date(2025, 1, 1))

    def test_search_pages_until_a_short_page(self):
        self.c.PER_PAGE = 2
        env = dict(os.environ, GH_TOKEN="fake-token-hubot")
        self.github(accounts=["hubot"], searches={"hubot": fixture("github-search.json")})
        days, _ = self.c.github_search_counts("github.com", "hubot", dt.date(2026, 3, 1), env)
        self.assertEqual(days, {"2026-03-09": 1, "2026-03-10": 1})
        self.assertEqual(len(self.calls("gh api")), 2)

    def test_search_stops_at_its_page_cap(self):
        self.c.PER_PAGE, self.c.SEARCH_PAGES = 1, 2
        env = dict(os.environ, GH_TOKEN="fake-token-hubot")
        self.github(accounts=["hubot"], searches={"hubot": fixture("github-search.json")})
        self.c.github_search_counts("github.com", "hubot", dt.date(2026, 2, 1), env)
        self.assertEqual(len(self.calls("gh api")), 2)


class Merge(Forge):
    def test_splice_keeps_old_days_before_the_cut_and_fresh_ones_after(self):
        old = {"2026-03-01": 5, "2026-03-08": 9, "2026-03-09": 9}
        fresh = {"2026-03-07": 1, "2026-03-09": 2, "2026-03-10": 4}
        self.assertEqual(
            self.c.splice(old, fresh, "2026-03-08"),
            {"2026-03-01": 5, "2026-03-09": 2, "2026-03-10": 4},
        )

    def test_full_then_light_refresh(self):
        config = self.config(gitlab=[{"name": "work", "host": HOST}])
        self.c.refresh("full", config)
        cache = self.c.load()
        self.assertEqual(set(cache["forges"]), {"work", "github:octocat"})
        gh = cache["forges"]["github:octocat"]["days"]
        self.assertNotIn("2025-03-09", gh)
        self.assertEqual(gh["2025-03-10"], 2)
        self.assertNotIn("2025-03-05", cache["forges"]["work"]["days"])

        cal = fixture("github-calendar.json")
        cal["days"].update({"2026-03-02": 99, "2026-03-10": 8})
        self.github(accounts=["octocat"], calendars={"octocat": cal})
        self.c.refresh("light", config)
        gh = self.c.load()["forges"]["github:octocat"]["days"]
        self.assertEqual(gh["2026-03-02"], 7)
        self.assertEqual(gh["2026-03-10"], 8)

    def test_gitlab_refetches_from_its_last_sync_less_an_overlap(self):
        config = self.config(gitlab=[{"name": "work", "host": HOST}], github={"accounts": []})
        self.c.refresh("full", config)
        self.gitlab(HOST, [{"action_name": "commented on", "created_at": "2026-03-11T10:00:00Z"}])
        self.c.today = lambda: dt.date(2026, 3, 12)
        self.c.refresh("light", config)
        self.assertIn("after=2026-03-06", self.calls("glab")[-2])
        self.assertEqual(self.c.load()["forges"]["work"]["days"], {"2026-01-15": 1, "2026-03-11": 1})

    def test_a_failed_gh_login_keeps_the_account_and_shows_why(self):
        self.c.refresh("full", self.config())
        self.github(accounts=["octocat"], broken=["octocat"], failed=["octocat"])
        self.c.refresh("full", self.config())
        entry = self.c.load()["forges"]["github:octocat"]
        self.assertEqual(entry["days"]["2026-03-09"], 520)
        self.assertTrue(entry["error"])

    def test_gh_logged_out_keeps_every_account(self):
        self.c.refresh("full", self.config())
        self.github(accounts=[])
        self.c.refresh("full", self.config())
        cache = self.c.load()
        self.assertIn("github:octocat", cache["forges"])
        self.assertIn("not logged into", cache["gh_error"])
        self.assertIn("warn\tgh: You are not logged into", self.c.render(cache, TODAY, "auto"))

    def test_a_failing_forge_keeps_its_counts(self):
        config = self.config()
        self.c.refresh("full", config)
        self.github(accounts=["octocat"], broken=["octocat"])
        self.c.refresh("full", config)
        entry = self.c.load()["forges"]["github:octocat"]
        self.assertEqual(entry["days"]["2026-03-09"], 520)
        self.assertIn("502", entry["error"])

    def test_an_empty_calendar_falls_back_to_search(self):
        self.github(
            accounts=["hubot"],
            calendars={"hubot": {"days": {}}},
            searches={"hubot": fixture("github-search.json")},
        )
        self.c.refresh("full", self.config())
        out = self.c.render(self.c.load(), TODAY, "auto")
        self.assertIn("forge\t~gh hubot\t3\t", out)

    def test_forges_left_out_of_the_config_are_dropped(self):
        self.gitlab("old.example.com", fixture("gitlab-events.json"))
        self.c.refresh("full", self.config(gitlab=[{"name": "old", "host": "old.example.com"}]))
        self.c.refresh("full", self.config(gitlab=[{"name": "work", "host": HOST}], github={"accounts": []}))
        self.assertEqual(set(self.c.load()["forges"]), {"work"})

    def test_render_merges_every_forge(self):
        self.c.refresh("full", self.config(gitlab=[{"name": "work", "host": HOST}]))
        out = dict(
            line.split("\t", 1) for line in self.c.render(self.c.load(), TODAY, [1, 10, 500]).splitlines()
        )
        self.assertEqual(out["day"], "5")
        self.assertEqual(out["week"], "526")
        self.assertEqual(out["total"], "538")
        self.assertEqual(out["scale"], "1,10,500")
        self.assertEqual(out["view"], "detailed")
        self.assertEqual(out["streak"], "3\t3")
        self.assertEqual(out["busiest"], "Mon 09 Mar\t521")
        self.assertTrue(out["cells"].endswith("0131"))
        self.assertEqual(out["last7"].split(",")[-2:], ["Mon 09 Mar:521", "Tue 10 Mar:5"])


class Kinds(Forge):
    def out(self, scale="auto"):
        rendered = self.c.render(self.c.load(), self.c.today(), scale)
        return dict(line.split("\t", 1) for line in rendered.splitlines())

    def test_each_gitlab_event_has_its_kind(self):
        got = [self.c.kind(e) for e in fixture("gitlab-events.json")]
        self.assertEqual(got, ["prs", "commits", "reviews", None, None, "commits", None, "comments", "prs"])

    def test_render_adds_up_the_kinds_of_every_forge(self):
        self.c.refresh("full", self.config(gitlab=[{"name": "work", "host": HOST}]))
        out = self.out([1, 10, 500])
        self.assertEqual(out["kinds"], "commits:402,prs:91,reviews:31,issues:10,comments:1,repos:1,private:2")
        self.assertEqual(sum(int(k.split(":")[1]) for k in out["kinds"].split(",")), int(out["total"]))

    def test_search_tells_pull_requests_from_issues(self):
        self.github(
            accounts=["hubot"],
            calendars={"hubot": {"days": {}}},
            searches={"hubot": fixture("github-search.json")},
        )
        self.c.refresh("full", self.config())
        want = "commits:0,prs:1,reviews:0,issues:2,comments:0,repos:0,private:0"
        self.assertEqual(self.out()["kinds"], want)

    def test_a_light_refresh_keeps_every_kind(self):
        config = self.config(gitlab=[{"name": "work", "host": HOST}])
        self.c.refresh("full", config)
        later = {"action_name": "commented on", "created_at": "2026-03-11T10:00:00Z"}
        self.gitlab(HOST, fixture("gitlab-events.json") + [later])
        self.c.today = lambda: dt.date(2026, 3, 12)
        self.c.refresh("light", config)
        self.assertEqual(
            self.out()["kinds"], "commits:402,prs:91,reviews:31,issues:10,comments:2,repos:1,private:2"
        )

    def test_one_calendar_request_stores_a_month_of_kinds_by_day(self):
        self.c.refresh("full", self.config())
        entry = self.c.load()["forges"]["github:octocat"]
        self.assertEqual(
            entry["kind_days"],
            {
                "2026-03-02": {"commits": 5, "issues": 2},
                "2026-03-09": {"commits": 500, "reviews": 20},
                "2026-03-10": {"commits": 2, "prs": 1},
            },
        )
        self.assertEqual(entry["kinds"]["commits"], 400)
        calls = self.calls("gh api")
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0].count("contributionsCollection"), 2 + 30)

    def test_a_light_refresh_asks_for_its_two_days_and_keeps_the_month(self):
        config = self.config()
        self.c.refresh("full", config)
        cal = fixture("github-calendar.json")
        cal["kind_days"]["2026-03-11"] = {"reviews": 3}
        self.github(accounts=["octocat"], calendars={"octocat": cal})
        self.c.today = lambda: dt.date(2026, 3, 11)
        self.c.refresh("light", config)
        self.assertEqual(self.calls("gh api")[-1].count("contributionsCollection"), 2 + 2)
        kind_days = self.c.load()["forges"]["github:octocat"]["kind_days"]
        self.assertEqual(kind_days["2026-03-11"], {"reviews": 3})
        self.assertEqual(kind_days["2026-03-02"], {"commits": 5, "issues": 2})

    def test_a_calendar_cache_without_kinds_by_day_gets_a_full_refresh(self):
        config = self.config()
        self.c.refresh("full", config)
        cache = self.c.load()
        cache["forges"]["github:octocat"].pop("kind_days")
        self.c.save(cache)
        self.c.refresh("light", config)
        self.assertEqual(self.calls("gh api")[-1].count("contributionsCollection"), 2 + 30)
        self.assertIn("2026-03-02", self.c.load()["forges"]["github:octocat"]["kind_days"])

    def forget_kinds(self):
        cache = self.c.load()
        for entry in cache["forges"].values():
            entry.pop("kinds", None)
            entry.pop("kind_days", None)
        self.c.save(cache)

    def test_a_cache_from_before_kinds_gets_the_whole_year_of_gitlab_kinds(self):
        config = self.config(gitlab=[{"name": "work", "host": HOST}], github={"accounts": []})
        self.c.refresh("full", config)
        self.forget_kinds()
        self.c.refresh("light", config)
        out = self.out()
        self.assertEqual(sum(int(k.split(":")[1]) for k in out["kinds"].split(",")), int(out["total"]))

    def test_a_cache_from_before_kinds_gets_the_whole_year_of_search_kinds(self):
        self.github(
            accounts=["hubot"],
            calendars={"hubot": {"days": {}}},
            searches={"hubot": fixture("github-search.json")},
        )
        self.c.refresh("full", self.config())
        self.forget_kinds()
        self.c.refresh("light", self.config())
        self.assertEqual(
            self.out()["kinds"], "commits:0,prs:1,reviews:0,issues:2,comments:0,repos:0,private:0"
        )


class Periods(unittest.TestCase):
    def setUp(self):
        self.c = load_helper()
        self.forges = {
            "work": {
                "kind_days": {
                    "2025-03-09": {"commits": 100},
                    "2025-03-11": {"commits": 1},
                    "2026-02-08": {"prs": 2},
                    "2026-02-10": {"prs": 3},
                    "2026-03-04": {"reviews": 4},
                    "2026-03-05": {"comments": 5},
                    "2026-03-10": {"commits": 6},
                    "2026-03-11": {"commits": 1000},
                }
            },
            "github:octocat": {
                "kinds": {"commits": 70, "issues": 7},
                "kind_days": {"2026-03-09": {"commits": 8}, "2026-03-10": {"issues": 9}},
            },
        }

    def kinds(self, days):
        got = self.c.period_kinds(self.forges, TODAY, days)
        return {k: n for k, n in got.items() if n}

    def test_a_period_counts_its_last_days_up_to_today(self):
        self.assertEqual(self.kinds(1), {"commits": 6, "issues": 9})
        self.assertEqual(self.kinds(7), {"commits": 14, "issues": 9, "comments": 5, "reviews": 4})
        self.assertEqual(self.kinds(30), {"commits": 14, "issues": 9, "comments": 5, "reviews": 4, "prs": 3})

    def test_twelve_months_take_the_year_totals_where_a_forge_has_them(self):
        self.assertEqual(
            self.kinds(None), {"commits": 77, "issues": 7, "prs": 5, "reviews": 4, "comments": 5}
        )

    def test_render_prints_every_period_and_the_default(self):
        out = self.c.render({"forges": self.forges}, TODAY, "auto", period="7d").splitlines()
        self.assertIn("period\t7d", out)
        self.assertIn("kinds_in\ttoday\tcommits:6,prs:0,reviews:0,issues:9,comments:0,repos:0,private:0", out)
        self.assertIn("kinds\tcommits:77,prs:5,reviews:4,issues:7,comments:5,repos:0,private:0", out)
        self.assertEqual(
            [line.split("\t")[1] for line in out if line.startswith("kinds_in")], ["today", "7d", "30d"]
        )


class ForgeFilter(Forge):
    def setUp(self):
        super().setUp()
        self.c.refresh("full", self.config(gitlab=[{"name": "work", "host": HOST}]))

    def out(self, forge=None):
        rendered = self.c.render(self.c.load(), TODAY, "auto", forge=forge)
        return rendered.splitlines()

    def fields(self, lines):
        return dict(line.split("\t", 1) for line in lines if not line.startswith(("forge\t", "kinds_in\t")))

    def test_the_choices_are_each_gitlab_name_and_the_github_host(self):
        got = self.fields(self.out())
        self.assertEqual(got["forges"], "work\tgithub.com")
        self.assertEqual(got["filter"], "")

    def test_a_filter_counts_only_that_forge(self):
        whole = self.fields(self.out())
        work = self.out("work")
        github = self.out("github.com")
        self.assertEqual(self.fields(work)["filter"], "work")
        self.assertEqual(self.fields(github)["filter"], "github.com")
        self.assertEqual(self.fields(github)["forges"], "work\tgithub.com")
        self.assertEqual([line.split("\t")[1] for line in work if line.startswith("forge\t")], ["work"])
        self.assertEqual(
            [line.split("\t")[1] for line in github if line.startswith("forge\t")], ["gh octocat"]
        )
        for key in ("total", "week", "day"):
            self.assertEqual(
                int(self.fields(work)[key]) + int(self.fields(github)[key]), int(whole[key]), key
            )
        self.assertNotEqual(self.fields(work)["cells"], whole["cells"])
        kinds = self.fields(github)["kinds"]
        self.assertEqual(
            sum(int(k.split(":")[1]) for k in kinds.split(",")), int(self.fields(github)["total"])
        )

    def test_no_filter_and_an_unknown_one_draw_every_forge(self):
        self.assertEqual(self.out("gone.example.com"), self.out())

    def warns(self, cache, forge=None):
        return any(
            line.startswith("warn\tgh:")
            for line in self.c.render(cache, TODAY, "auto", forge=forge).splitlines()
        )

    def test_the_gh_warning_shows_unless_the_filter_leaves_github_out(self):
        cache = self.c.load()
        cache["gh_error"] = "You are not logged into any GitHub hosts"
        self.assertTrue(self.warns(cache))
        self.assertTrue(self.warns(cache, "github.com"))
        self.assertFalse(self.warns(cache, "work"))
        cache["forges"] = {k: e for k, e in cache["forges"].items() if e["kind"] == "gitlab"}
        self.assertTrue(self.warns(cache))

    def test_one_forge_is_one_choice(self):
        cache = self.c.load()
        cache["forges"] = {k: e for k, e in cache["forges"].items() if e["kind"] == "gitlab"}
        got = self.fields(self.c.render(cache, TODAY, "auto").splitlines())
        self.assertEqual(got["forges"], "work")

    def test_a_gitlab_name_cannot_be_the_github_host(self):
        with self.assertRaises(self.c.ConfigError):
            self.config(gitlab=[{"name": "github.com", "host": HOST}])
        with self.assertRaises(self.c.ConfigError):
            self.config(github={"host": "git.example.com"}, gitlab=[{"host": "git.example.com"}])
        with self.assertRaisesRegex(self.c.ConfigError, "is the GitHub host"):
            self.config(gitlab=[{"name": "github.com", "host": HOST}])
        off = self.config(github={"accounts": []}, gitlab=[{"name": "github.com", "host": HOST}])
        self.assertEqual(off["gitlab"][0]["name"], "github.com")
        with self.assertRaises(self.c.ConfigError):
            self.config(github={"host": ["github.com"]})

    def test_show_takes_the_filter_from_its_arguments(self):
        path = os.path.join(self.root, "config.toml")
        with open(path, "w") as f:
            f.write(f'[[gitlab]]\nname = "work"\nhost = "{HOST}"\n')
        os.environ["THURBOX_CONTRIBUTIONS_CONFIG"] = path
        self.addCleanup(os.environ.pop, "THURBOX_CONTRIBUTIONS_CONFIG", None)
        self.c.start_background = lambda _mode: None
        printed = []
        self.c.print = printed.append
        self.addCleanup(delattr, self.c, "print")
        self.assertEqual(self.c.main(["contributions", "show", "--forge", "work"]), 0)
        self.assertIn("filter\twork", printed[0].splitlines())


class Scale(unittest.TestCase):
    def setUp(self):
        self.c = load_helper()

    def test_auto_spreads_levels_on_a_log_scale(self):
        self.assertEqual(self.c.auto_scale(0), [1])
        self.assertEqual(self.c.auto_scale(8), [1, 2, 3, 5])
        self.assertEqual(self.c.auto_scale(600), [1, 2, 5, 20, 50, 200])

    def test_levels(self):
        bounds = [1, 10, 50, 100, 200, 500]
        got = [self.c.level(n, bounds) for n in (0, 1, 9, 10, 99, 100, 499, 500, 2000)]
        self.assertEqual(got, [0, 1, 1, 2, 3, 4, 5, 6, 6])

    def test_scale_must_start_at_one_and_rise(self):
        for bad in ([10, 50], [1, 1], [1, 2, 3, 4, 5, 6, 7, 8], "many", [1, True]):
            with self.assertRaises(self.c.ConfigError, msg=bad):
                self.c.parse_scale(bad)


class Config(unittest.TestCase):
    def setUp(self):
        self.c = load_helper()

    def test_the_example_parses(self):
        cfg = self.c.load_config(os.path.join(ROOT, "config.example.toml"))
        self.assertEqual(
            cfg,
            {
                "view": "detailed",
                "period": "12mo",
                "github": {"host": "github.com", "accounts": "all"},
                "gitlab": [],
                "scale": "auto",
            },
        )

    def test_no_file_means_every_gh_account_and_no_gitlab(self):
        cfg = self.c.load_config(os.path.join(tempfile.gettempdir(), "no-such-contributions.toml"))
        self.assertEqual(cfg["github"]["accounts"], "all")
        self.assertEqual(cfg["gitlab"], [])

    def test_view_is_detailed_kinds_or_simple(self):
        self.assertEqual(self.c.parse_config({})["view"], "detailed")
        self.assertEqual(self.c.parse_config({"view": "simple"})["view"], "simple")
        self.assertEqual(self.c.parse_config({"view": "kinds"})["view"], "kinds")
        with self.assertRaises(self.c.ConfigError):
            self.c.parse_config({"view": "compact"})

    def test_period_is_today_7d_30d_or_12mo(self):
        self.assertEqual(self.c.parse_config({})["period"], "12mo")
        for period in ("today", "7d", "30d", "12mo"):
            self.assertEqual(self.c.parse_config({"period": period})["period"], period)
        with self.assertRaises(self.c.ConfigError):
            self.c.parse_config({"period": "week"})

    def test_gitlab_names_default_to_the_host_and_must_be_unique(self):
        cfg = self.c.parse_config({"gitlab": [{"host": HOST}]})
        self.assertEqual(cfg["gitlab"], [{"name": HOST, "host": HOST}])
        with self.assertRaises(self.c.ConfigError):
            self.c.parse_config({"gitlab": [{"host": HOST}, {"host": HOST}]})


if __name__ == "__main__":
    unittest.main()
