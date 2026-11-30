"""Exercise the privileged workflow's actual scripts with local GitHub fixtures."""

import copy
import json
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest


WORKFLOW = Path(__file__).parents[2] / "workflows/commit-generated-compose.yml"
REPOSITORY = "junr03/electricpeak"
HEAD = "a" * 40


def workflow_scripts():
    lines = WORKFLOW.read_text().splitlines()
    scripts = []
    for index, line in enumerate(lines):
        if line.strip() != "script: |":
            continue
        indentation = len(line) - len(line.lstrip())
        body = []
        for following in lines[index + 1:]:
            if following.strip() and len(following) - len(following.lstrip()) <= indentation:
                break
            body.append(following)
        scripts.append(textwrap.dedent("\n".join(body)))
    return scripts


HARNESS = r"""
const { readFileSync, mkdirSync, writeFileSync, symlinkSync } = require('node:fs');
const { createHash } = require('node:crypto');
const fixture = JSON.parse(readFileSync(0, 'utf8'));
const calls = [], outputs = {};
const content = '# generated module\n';
mkdirSync('generated/containers/source/utilities', { recursive: true });
writeFileSync('generated/artifact-root.txt', '');
const artifact = 'generated/containers/source/utilities/docker-compose.nix';
if (fixture.artifact === 'symlink') {
  writeFileSync('outside.nix', content);
  symlinkSync('../../../outside.nix', artifact);
} else {
  writeFileSync(artifact, content);
}
if (fixture.artifact === 'unexpected') writeFileSync('generated/unexpected.sh', 'exit 0');
const record = (name, response) => async args => {
  calls.push({ name, args });
  return { data: response };
};
const currentSha = createHash('sha1').update(`blob ${Buffer.byteLength(content)}\0`).update(content).digest('hex');
const github = { rest: {
  pulls: { get: record('getPull', fixture.pull) },
  git: {
    getCommit: record('getCommit', { tree: { sha: 'base-tree' } }),
    getTree: record('getTree', { tree: fixture.current ? [{ type: 'blob', path: 'containers/source/utilities/docker-compose.nix', sha: currentSha }] : [] }),
    createTree: record('createTree', { sha: 'generated-tree' }),
    createCommit: record('createCommit', { sha: 'generated-commit' }),
    updateRef: record('updateRef', {}),
  },
  actions: { createWorkflowDispatch: record('dispatch', {}) },
} };
const core = { setOutput: (name, value) => { outputs[name] = value; }, notice: () => {} };
const context = { repo: { owner: 'junr03', repo: 'electricpeak' }, payload: { workflow_run: fixture.run } };
if (fixture.dispatchBranch !== undefined) process.env.PR_BRANCH = fixture.dispatchBranch;
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor;
(async () => {
  let error;
  try { await new AsyncFunction('github', 'core', 'context', fixture.script)(github, core, context); }
  catch (failure) { error = failure.message; }
  process.stdout.write(JSON.stringify({ calls, outputs, error }));
})();
"""


class ComposeGenerationTests(unittest.TestCase):
    def fixture(self, base="main"):
        return {
            "pull": {
                "state": "open",
                "base": {"ref": base, "repo": {"full_name": REPOSITORY}},
                "head": {"ref": "feature/second", "sha": HEAD, "repo": {"full_name": REPOSITORY}},
            },
            "run": {
                "head_branch": "feature/second",
                "pull_requests": [{"number": 53, "head": {"ref": "feature/second", "sha": HEAD}}],
            },
        }

    def execute(self, fixture, script=0):
        fixture = copy.deepcopy(fixture)
        fixture["script"] = workflow_scripts()[script]
        with tempfile.TemporaryDirectory() as tmp:
            result = subprocess.run(
                ["node", "-e", HARNESS], input=json.dumps(fixture), text=True,
                capture_output=True, cwd=tmp, check=True,
            )
        return json.loads(result.stdout)

    def test_repair_workflow_accepts_failed_checks_but_rejects_cancelled_and_fork_runs(self):
        lines = WORKFLOW.read_text().splitlines()
        start = lines.index("    if: >-") + 1
        condition = []
        for line in lines[start:]:
            if len(line) - len(line.lstrip()) <= 4:
                break
            condition.append(line.strip())
        expression = " ".join(condition)
        for conclusion in ("success", "failure", "cancelled", "timed_out", "skipped"):
            for event, repository in (("pull_request", REPOSITORY), ("push", REPOSITORY), ("pull_request", "someone/fork")):
                with self.subTest(conclusion=conclusion, event=event, repository=repository):
                    allowed = self.evaluate(expression, {
                        "event": {"workflow_run": {"conclusion": conclusion, "event": event,
                                  "head_repository": {"full_name": repository}}},
                        "repository": REPOSITORY,
                    })
                    self.assertEqual(allowed, conclusion in ("success", "failure") and event == "pull_request" and repository == REPOSITORY)

    @staticmethod
    def evaluate(expression, github):
        script = "const f=JSON.parse(require('node:fs').readFileSync(0,'utf8')); process.stdout.write(JSON.stringify(new Function('github', 'return ('+f.expression+')')(f.github)));"
        result = subprocess.run(["node", "-e", script], input=json.dumps({"expression": expression, "github": github}),
                                text=True, capture_output=True, check=True)
        return json.loads(result.stdout)

    def run_freshness_check(self, event, stale):
        workflow = WORKFLOW.with_name("ci.yml").read_text().splitlines()
        start = next(i for i, line in enumerate(workflow) if line.strip() == "- name: Check committed Compose modules are current")
        block = []
        for line in workflow[start + 1:]:
            if line.strip() and len(line) - len(line.lstrip()) <= 6:
                break
            block.append(line)
        condition = next((line.strip()[4:] for line in block if line.strip().startswith("if: ")), None)
        if condition and not self.evaluate(condition, {"event_name": event}):
            return None
        run_index = next(i for i, line in enumerate(block) if line.strip().startswith("run: "))
        run = block[run_index].strip()[5:]
        if run == "|":
            run = textwrap.dedent("\n".join(block[run_index + 1:]))

        def initialize(root, changed):
            root.mkdir(exist_ok=True)
            subprocess.run(["git", "init", "--quiet", str(root)], check=True)
            target = root / "containers/source/utilities/docker-compose.nix"
            target.parent.mkdir(parents=True)
            target.write_text("old image\n" if changed else "current image\n")
            subprocess.run(["git", "-C", str(root), "add", "."], check=True)
            subprocess.run(["git", "-C", str(root), "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                            "-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "fixture"], check=True)
            target.write_text("current image\n")

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            # On PRs the validation checkout already contains generated output.
            # Only pr-head retains the diff against the committed PR files.
            initialize(root, stale if event != "pull_request" else False)
            if event == "pull_request":
                initialize(root / "pr-head", stale)
            result = subprocess.run(["bash", "-e", "-c", run], cwd=root, text=True, capture_output=True,
                                    env={**os.environ, "GITHUB_EVENT_NAME": event})
            return result.returncode

    def test_pr_freshness_check_rejects_uncommitted_generation(self):
        result = self.run_freshness_check("pull_request", stale=True)
        self.assertIsNotNone(result, "PRs skipped the committed Compose check, allowing premature merges")
        self.assertNotEqual(result, 0)

    def test_pr_freshness_check_accepts_committed_generation(self):
        self.assertEqual(self.run_freshness_check("pull_request", stale=False), 0)

    def test_main_freshness_check_still_rejects_drift(self):
        self.assertNotEqual(self.run_freshness_check("push", stale=True), 0)
        self.assertEqual(self.run_freshness_check("push", stale=False), 0)

    def test_commits_generated_artifact_for_main_and_stacked_prs(self):
        for base in ("main", "feature/first", "feature/second-level"):
            with self.subTest(base=base):
                result = self.execute(self.fixture(base))
                self.assertNotIn("error", result)
                writes = {call["name"]: call["args"] for call in result["calls"]}
                self.assertIn("createCommit", writes, "Eligible PR was skipped before committing its generated module")
                self.assertEqual(writes["createCommit"]["parents"], [HEAD])
                self.assertEqual(writes["createTree"]["tree"], [{
                    "path": "containers/source/utilities/docker-compose.nix", "mode": "100644",
                    "type": "blob", "content": "# generated module\n",
                }])
                self.assertEqual(writes["updateRef"], {
                    "owner": "junr03", "repo": "electricpeak", "ref": "heads/feature/second",
                    "sha": "generated-commit", "force": False,
                })
                self.assertEqual(result["outputs"], {"changed": "true", "branch": "feature/second"})

    def test_refuses_ineligible_or_advanced_pull_requests(self):
        cases = []
        for mutate in (
            lambda f: f["pull"].update(state="closed"),
            lambda f: f["pull"]["head"]["repo"].update(full_name="someone/fork"),
            lambda f: f["pull"]["base"]["repo"].update(full_name="someone/fork"),
            lambda f: f["pull"]["head"].update(sha="b" * 40),
            lambda f: f["pull"]["head"].update(ref="main"),
            lambda f: f["pull"]["head"].update(ref="renamed-branch"),
            lambda f: f["run"].update(pull_requests=[]),
        ):
            fixture = self.fixture("feature/first")
            mutate(fixture)
            cases.append(fixture)
        for fixture in cases:
            with self.subTest(fixture=fixture):
                result = self.execute(fixture)
                self.assertNotIn("error", result)
                self.assertFalse(any(call["name"] in ("createTree", "createCommit", "updateRef") for call in result["calls"]))
                self.assertEqual(result["outputs"], {"changed": "false"})

    def test_rejects_unexpected_artifacts_before_writing(self):
        for artifact in ("unexpected", "symlink"):
            with self.subTest(artifact=artifact):
                fixture = self.fixture("feature/first")
                fixture["artifact"] = artifact
                result = self.execute(fixture)
                self.assertIn("error", result)
                self.assertFalse(any(call["name"] in ("createTree", "createCommit", "updateRef") for call in result["calls"]))

    def test_current_modules_do_not_create_another_commit(self):
        fixture = self.fixture("feature/first")
        fixture["current"] = True
        result = self.execute(fixture)
        self.assertNotIn("error", result)
        self.assertFalse(any(call["name"] in ("createTree", "createCommit", "updateRef") for call in result["calls"]))
        self.assertEqual(result["outputs"], {"changed": "false"})

    def test_revalidation_dispatches_only_a_build_for_the_pr_branch(self):
        fixture = self.fixture("feature/first")
        fixture["dispatchBranch"] = "feature/second"
        result = self.execute(fixture, script=1)
        self.assertNotIn("error", result)
        self.assertEqual(result["calls"], [{"name": "dispatch", "args": {
            "owner": "junr03", "repo": "electricpeak", "workflow_id": "ci.yml",
            "ref": "feature/second", "inputs": {"activate": "false"},
        }}])

    def test_invalid_dispatch_branch_is_rejected(self):
        for branch in ("", "feature\nmain", "feature\rmain"):
            with self.subTest(branch=branch):
                fixture = self.fixture()
                fixture["dispatchBranch"] = branch
                result = self.execute(fixture, script=1)
                self.assertIn("error", result)
                self.assertEqual(result["calls"], [])


if __name__ == "__main__":
    unittest.main()
