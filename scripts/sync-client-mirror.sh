#!/usr/bin/env bash
# Extracts client/ from the Mintyx monorepo back into a standalone root-level
# Myntra repository structure (restoring root .gitmodules with core/Clash.Meta
# and plugins/prism_ui paths and 160000 gitlink entries) and pushes (or dry-runs)
# a fast-forward commit to the target Myntra mirror repository.
#
# Usage: scripts/sync-client-mirror.sh <target-git-url-or-path> [--dry-run] [--branch <branch>] [--ref <ref>]
set -euo pipefail

usage() {
  echo "Usage: $0 <target-git-url-or-path> [--dry-run] [--branch <branch>] [--ref <ref>]" >&2
  exit 2
}

target=""
dry_run=0
branch="main"
source_ref="HEAD"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)
      dry_run=1
      shift
      ;;
    --branch)
      [[ $# -ge 2 ]] || usage
      branch="$2"
      shift 2
      ;;
    --ref)
      [[ $# -ge 2 ]] || usage
      source_ref="$2"
      shift 2
      ;;
    -h|--help)
      usage
      ;;
    -*)
      echo "error: unknown option '$1'" >&2
      usage
      ;;
    *)
      if [[ -n "$target" ]]; then
        echo "error: unexpected extra argument '$1'" >&2
        usage
      fi
      target="$1"
      shift
      ;;
  esac
done

[[ -n "$target" ]] || usage

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

if ! monorepo_sha="$(git -C "$root" rev-parse --verify "${source_ref}^{commit}" 2>/dev/null)"; then
  echo "error: cannot resolve '$source_ref' in $root" >&2
  exit 1
fi
short_sha="$(git -C "$root" rev-parse --short=12 "$monorepo_sha")"

if ! git -C "$root" cat-file -e "${monorepo_sha}:client/pubspec.yaml" 2>/dev/null; then
  echo "error: client/pubspec.yaml is missing in $monorepo_sha; run scripts/import-client.sh first" >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

declare -a sub_paths=()
declare -a sub_urls=()
declare -a sub_branches=()
declare -a sub_shas=()

if git -C "$root" cat-file -e "${monorepo_sha}:.gitmodules" 2>/dev/null; then
  git -C "$root" show "${monorepo_sha}:.gitmodules" >"$work/root.gitmodules"
  while IFS= read -r key; do
    [[ -n "$key" ]] || continue
    section="${key%.path}"
    full_path="$(git config -f "$work/root.gitmodules" --get "$key")"
    [[ "$full_path" == client/* ]] || continue
    rel_path="${full_path#client/}"
    sub_url="$(git config -f "$work/root.gitmodules" --get "${section}.url")"
    sub_branch="$(git config -f "$work/root.gitmodules" --get "${section}.branch" || true)"
    sub_sha="$(git -C "$root" ls-tree "$monorepo_sha" -- "$full_path" | awk '$2 == "commit" { print $3; exit }')"
    if [[ -z "$sub_sha" ]]; then
      echo "error: client submodule '$full_path' has no 160000 gitlink entry in $monorepo_sha" >&2
      exit 1
    fi
    sub_paths+=("$rel_path")
    sub_urls+=("$sub_url")
    sub_branches+=("$sub_branch")
    sub_shas+=("$sub_sha")
  done < <(git config -f "$work/root.gitmodules" --name-only --get-regexp '^submodule\..*\.path$' || true)
fi

mirror="$work/mirror"
git init -q --initial-branch="$branch" "$mirror"
git -C "$mirror" config user.name "${SYNC_GIT_NAME:-github-actions[bot]}"
git -C "$mirror" config user.email "${SYNC_GIT_EMAIL:-41898282+github-actions[bot]@users.noreply.github.com}"
git -C "$mirror" remote add target "$target"

has_parent=0
if git -C "$mirror" ls-remote --exit-code --heads target "$branch" >/dev/null 2>&1; then
  git -C "$mirror" fetch -q --depth=1 target "$branch"
  git -C "$mirror" checkout -q -B "$branch" FETCH_HEAD
  has_parent=1
fi

if [[ "$has_parent" -eq 1 ]]; then
  git -C "$mirror" rm -rf -q --ignore-unmatch . >/dev/null 2>&1 || true
fi

git -C "$root" archive "${monorepo_sha}:client" | tar -x -C "$mirror"

rm -f "$mirror/.gitmodules"
for i in "${!sub_paths[@]}"; do
  sp="${sub_paths[$i]}"
  mkdir -p "$mirror/$sp"
  git config -f "$mirror/.gitmodules" "submodule.${sp}.path" "$sp"
  git config -f "$mirror/.gitmodules" "submodule.${sp}.url" "${sub_urls[$i]}"
  if [[ -n "${sub_branches[$i]}" ]]; then
    git config -f "$mirror/.gitmodules" "submodule.${sp}.branch" "${sub_branches[$i]}"
  fi
done

for i in "${!sub_paths[@]}"; do
  git -C "$mirror" update-index --add --cacheinfo "160000,${sub_shas[$i]},${sub_paths[$i]}"
done

git -C "$mirror" add -A

for i in "${!sub_paths[@]}"; do
  git -C "$mirror" update-index --add --cacheinfo "160000,${sub_shas[$i]},${sub_paths[$i]}"
done

if [[ "$has_parent" -eq 1 ]] && git -C "$mirror" diff --cached --quiet; then
  echo "==> mirror target ($branch) is already up to date with client/ ($short_sha)"
  exit 0
fi

# Preserve the monorepo commit message when it already satisfies client/tool/hooks/commit_msg.sh;
# otherwise emit a clean Conventional Commit summary referencing the monorepo revision.
raw_msg="$(git -C "$root" log -1 --format=%B "$monorepo_sha" | grep -viE '^Co-authored-by:.*(anthropic|claude|codex|copilot|cursor|devin|gemini|openai|\[bot\])' || true)"
printf '%s\n' "$raw_msg" >"$work/candidate_msg.txt"
if [[ -f "$mirror/tool/hooks/commit_msg.sh" ]] && bash "$mirror/tool/hooks/commit_msg.sh" "$work/candidate_msg.txt" >/dev/null 2>&1; then
  cp "$work/candidate_msg.txt" "$work/commit_msg.txt"
else
  printf 'chore(sync): mirror client tree from mintyx %s\n' "$short_sha" >"$work/commit_msg.txt"
fi

git -C "$mirror" commit -q -F "$work/commit_msg.txt"
mirror_commit="$(git -C "$mirror" rev-parse HEAD)"
file_count="$(git -C "$mirror" ls-files | wc -l | tr -d ' ')"

echo "==> prepared standalone Myntra commit $mirror_commit ($file_count entries) from mintyx $short_sha"
for i in "${!sub_paths[@]}"; do
  echo "  submodule ${sub_paths[$i]} @ ${sub_shas[$i]}"
done

if [[ "$dry_run" -eq 1 ]]; then
  echo "==> dry-run: skipping push of $mirror_commit to target ($branch)"
  exit 0
fi

git -C "$mirror" push -q target "HEAD:refs/heads/$branch"
echo "==> pushed $mirror_commit to target ($branch)"
