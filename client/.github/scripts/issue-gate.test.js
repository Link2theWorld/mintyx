const assert = require('node:assert/strict');
const path = require('node:path');
const test = require('node:test');
const gate = require('./issue-gate.js');

const root = path.join(__dirname, '..', '..');
const forms = gate.loadForms(root);
const repo = { owner: 'Link2theWorld', repo: 'Myntra' };

function form(name) {
  return forms.find((item) => item.name === name);
}

function completeBody(of) {
  return of.fields
    .map((field) => {
      const value =
        field.type === 'checkboxes'
          ? field.options.map((option) => `- [X] ${option.label}`).join('\n')
          : field.id === 'version'
            ? '4.2.0'
            : 'filled';
      return `### ${field.heading}\n\n${value}`;
    })
    .join('\n\n');
}

function issue(name, title) {
  const of = form(name);
  return { title, body: completeBody(of), labels: of.labels.map((label) => ({ name: label })) };
}

function problems(name, title) {
  return gate.problemsOf(issue(name, title), forms);
}

test('the form prefills the prefix the title check strips', () => {
  assert.equal(form('bug_report.yml').title, '[BUG] ');
});

test('a complete issue with a real title has no problems', () => {
  assert.deepEqual(problems('bug_report.yml', '[BUG] The app crashes on start'), []);
  assert.deepEqual(problems('bug_report.yml', 'Crash on start'), []);
});

function withVersion(version) {
  const of = form('bug_report.yml');
  const reported = issue('bug_report.yml', '[BUG] The app crashes on start');
  const heading = of.fields.find((field) => field.id === 'version').heading;
  return { ...reported, body: reported.body.replace(`### ${heading}\n\n4.2.0`, `### ${heading}\n\n${version}`) };
}

test('a version from either release line, a tag or a commit is one to report from', () => {
  for (const version of ['4.2.0', 'v4.1.1', 'concord-v4.2.0', 'android-v1.0.1', 'Myntra Concord 4.2.0', 'af339915']) {
    assert.deepEqual(gate.problemsOf(withVersion(version), forms), [], version);
  }
});

test('words in place of a version are not', () => {
  for (const version of ['最新版', 'latest', '4.2']) {
    const found = gate.problemsOf(withVersion(version), forms);
    assert.equal(found.length, 1, version);
    assert.match(found[0], /^版本/, version);
  }
});

test('a title that is only the prefix is a problem, whatever its case or spacing', () => {
  for (const [name, title] of [
    ['bug_report.yml', '[BUG] '],
    ['bug_report.yml', '  [bug]'],
    ['bug_report.yml', ''],
  ]) {
    const found = problems(name, title);
    assert.equal(found.length, 1, `${name} ${JSON.stringify(title)}`);
    assert.match(found[0], /^标题：.*Title: add a one-line summary after \[/);
  }
});

function recorder() {
  const calls = [];
  const record = (name) => async (args) => {
    calls.push([name, args]);
    return { data: {} };
  };
  return {
    calls,
    github: {
      paginate: async () => [],
      rest: {
        issues: {
          listComments: null,
          createComment: record('createComment'),
          updateComment: record('updateComment'),
          deleteComment: record('deleteComment'),
          addLabels: record('addLabels'),
          removeLabel: record('removeLabel'),
        },
      },
    },
  };
}

function context(payloadIssue) {
  return {
    repo,
    payload: {
      issue: {
        number: 1,
        state: 'open',
        author_association: 'NONE',
        created_at: '2026-11-21T00:00:00Z',
        ...payloadIssue,
      },
      repository: { html_url: 'https://github.com/Link2theWorld/Myntra' },
    },
  };
}

test('a bare prefix title labels the issue needs-info and says so in the comment', async () => {
  const { calls, github: stub } = recorder();
  await gate.check({ github: stub, context: context(issue('bug_report.yml', '[BUG] ')), root });
  const comment = calls.find(([name]) => name === 'createComment');
  assert.ok(comment);
  assert.match(comment[1].body, /Title: add a one-line summary after \[BUG\]/);
  assert.deepEqual(calls.find(([name]) => name === 'addLabels')[1].labels, ['needs-info']);
});

test('giving the title clears the label once nothing else is missing', async () => {
  const { calls, github: stub } = recorder();
  const fixed = issue('bug_report.yml', '[BUG] The app crashes on start');
  fixed.labels.push({ name: 'needs-info' });
  await gate.check({ github: stub, context: context(fixed), root });
  assert.deepEqual(
    calls.map(([name]) => name),
    ['removeLabel'],
  );
});
