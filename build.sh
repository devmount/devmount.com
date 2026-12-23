#!/usr/bin/env bash

# Abort on any error, so the last good index.html stays online
set -euo pipefail

source .env

# constants
VERSION='1.0.5'
GH_API_URL='https://api.github.com/graphql'
OUTPUT='index.tmp.html'

# Read JSON from stdin and print the given Python expression evaluated on it as d
json_get() {
  python3 -c "import json, sys; from functools import reduce; d = json.load(sys.stdin); print($1)"
}

# Escape a value for HTML output and for use as sed replacement
escape() {
  printf '%s' "$1" | tr '\n' ' ' | sed \
    -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g' \
    -e 's/[\\|&]/\\&/g'
}

# Do date calculations
YEAR=$(date +%Y)
AGE=$(( ($(date +%s) - $(date +%s -d "$BIRTH_DATE")) / 31556952 ))
PROFESSION_AGE=$(( ($(date +%s) - $(date +%s -d "$PROFESSION_SINCE_DATE")) / 31556952 ))
OPENSOURCE_AGE=$(( ($(date +%s) - $(date +%s -d "$OPENSOURCE_SINCE_DATE")) / 31556952 ))
COPYRIGHT_YEAR=$(date +%Y -d "$COPYRIGHT_SINCE_DATE")
GH_YEAR=$(date +%Y -d "$OPENSOURCE_SINCE_DATE")
FINGERPRINT_PREVIEW="$(echo ${PGP_FINGERPRINT_KEYBASE: -16} | sed 's/.\{4\}/& /g')"

# Build GitHub general stats
QUERY='{
  viewer {
    issues { totalCount }
    pullRequests { totalCount }
    gists(first: 100) {
      totalCount
      nodes { stargazers { totalCount } }
    }
    repositories(affiliations: OWNER, isFork: false, first: 100) {
      totalCount
      nodes { stargazers { totalCount } }
    }
    repositoriesContributedTo { totalCount }
  }
}'
QUERY="$(echo $QUERY)"
RESULT=$(curl -sf -H 'Content-Type: application/json' -H "Authorization: bearer $GITHUB_TOKEN" -X POST -d "{\"query\": \"query $QUERY\"}" $GH_API_URL)

GH_ISSUES=$(printf '%s' "$RESULT" | json_get "d['data']['viewer']['issues']['totalCount']")
GH_PRS=$(printf '%s' "$RESULT" | json_get "d['data']['viewer']['pullRequests']['totalCount']")
GH_REPOS_CREATED=$(printf '%s' "$RESULT" | json_get "len(d['data']['viewer']['repositories']['nodes'])")
GH_REPOS_CONTRIBUTED=$(printf '%s' "$RESULT" | json_get "d['data']['viewer']['repositoriesContributedTo']['totalCount']")
GH_STARS=$(printf '%s' "$RESULT" | json_get "reduce(lambda a, c: a + c['stargazers']['totalCount'], d['data']['viewer']['repositories']['nodes'], 0)")

QUERY_TEMPLATE='_YEAR: contributionsCollection(from: \"YEAR-01-01T00:00:00.000Z\") { totalCommitContributions totalPullRequestReviewContributions }'
QUERY=''
for i in $(seq $GH_YEAR $YEAR); do
  QUERY="${QUERY} ${QUERY_TEMPLATE//YEAR/$i}"
done
QUERY="{viewer{${QUERY}}}"
RESULT=$(curl -sf -H 'Content-Type: application/json' -H "Authorization: bearer $GITHUB_TOKEN" -X POST -d "{\"query\": \"query $QUERY\"}" $GH_API_URL)

GH_COMMITS=$(printf '%s' "$RESULT" | json_get "reduce(lambda a, c: a + c['totalCommitContributions'], d['data']['viewer'].values(), 0)")
GH_PRS_REVIEWED=$(printf '%s' "$RESULT" | json_get "reduce(lambda a, c: a + c['totalPullRequestReviewContributions'], d['data']['viewer'].values(), 0)")

# Build GitHub repository stats
GH_REPOS_LIST=(${REPOS_GITHUB//,/ })
GH_REPOS_COMMITS=()
GH_REPOS_STARS=()
GH_REPOS_DESCRIPTION=()
for r in "${GH_REPOS_LIST[@]}"; do
  GH_REPOS_COMMITS+=("$(curl -sf -I -H "Authorization: bearer $GITHUB_TOKEN" "https://api.github.com/repos/$r/commits?per_page=1" | sed -n '/^[Ll]ink:/ s/.*"next".*page=\([0-9]*\).*"last".*/\1/p')")
  RESULT=$(curl -sf -H "Authorization: bearer $GITHUB_TOKEN" "https://api.github.com/repos/$r")
  GH_REPOS_STARS+=("$(printf '%s' "$RESULT" | json_get "d['stargazers_count']")")
  GH_REPOS_DESCRIPTION+=("$(printf '%s' "$RESULT" | json_get "d['description']")")
done

# Build dev.to post stats
DEV_POSTS_LIST=(${POSTS_DEV//,/ })
DEV_POSTS_REACTIONS=()
DEV_POSTS_COMMENTS=()
DEV_POSTS_READING_TIME=()
for p in "${DEV_POSTS_LIST[@]}"; do
  RESULT=$(curl -sf "https://dev.to/api/articles/$p")
  DEV_POSTS_REACTIONS+=("$(printf '%s' "$RESULT" | json_get "d['positive_reactions_count']")")
  DEV_POSTS_COMMENTS+=("$(printf '%s' "$RESULT" | json_get "d['comments_count']")")
  DEV_POSTS_READING_TIME+=("$(printf '%s' "$RESULT" | json_get "d['reading_time_minutes']")")
done

# Create a new temporary file from template
cp template.html "$OUTPUT"

# Update file while replacing all markers
# Replace general markers
sed -i \
  -e "s|{{user_github}}|$(escape "$USER_GITHUB")|g" \
  -e "s|{{user_dev}}|$(escape "$USER_DEV")|g" \
  -e "s|{{user_medium}}|$(escape "$USER_MEDIUM")|g" \
  -e "s|{{user_mastodon}}|$(escape "$USER_MASTODON")|g" \
  -e "s|{{user_dailydev}}|$(escape "$USER_DAILYDEV")|g" \
  -e "s|{{user_linkedin}}|$(escape "$USER_LINKEDIN")|g" \
  -e "s|{{user_xing}}|$(escape "$USER_XING")|g" \
  -e "s|{{user_stackoverflow}}|$(escape "$USER_STACKOVERFLOW")|g" \
  -e "s|{{user_keybase}}|$(escape "$USER_KEYBASE")|g" \
  -e "s|{{user_codepen}}|$(escape "$USER_CODEPEN")|g" \
  -e "s|{{user_x}}|$(escape "$USER_X")|g" \
  -e "s|{{user_matrix}}|$(escape "$USER_MATRIX")|g" \
  -e "s|{{pgp_fingerprint_keybase}}|$(escape "$PGP_FINGERPRINT_KEYBASE")|g" \
  -e "s|{{email}}|$(escape "$EMAIL")|g" \
  -e "s|{{url_legal}}|$(escape "$PAGE_URL_LEGAL")|g" \
  -e "s|{{url_privacy}}|$(escape "$PAGE_URL_PRIVACY")|g" \
  -e "s|{{url_donation}}|$(escape "$PAGE_URL_DONATION")|g" \
  -e "s|{{url_sponsoring}}|$(escape "$PAGE_URL_SPONSORING")|g" \
  "$OUTPUT"

# Replace computed markers
sed -i \
  -e "s|{{version}}|$VERSION|g" \
  -e "s|{{updated_on}}|$(date +%F\ %H:%M)|g" \
  -e "s|{{year}}|$YEAR|g" \
  -e "s|{{age}}|$AGE|g" \
  -e "s|{{profession_age}}|$PROFESSION_AGE|g" \
  -e "s|{{opensource_age}}|$OPENSOURCE_AGE|g" \
  -e "s|{{gh_issues}}|$(escape "$GH_ISSUES")|g" \
  -e "s|{{gh_prs}}|$(escape "$GH_PRS")|g" \
  -e "s|{{gh_repos_created}}|$(escape "$GH_REPOS_CREATED")|g" \
  -e "s|{{gh_repos_contributed}}|$(escape "$GH_REPOS_CONTRIBUTED")|g" \
  -e "s|{{gh_prs_reviewed}}|$(escape "$GH_PRS_REVIEWED")|g" \
  -e "s|{{gh_commits}}|$(escape "$GH_COMMITS")|g" \
  -e "s|{{gh_stars}}|$(escape "$GH_STARS")|g" \
  -e "s|{{fingerprint_preview}}|$(escape "$FINGERPRINT_PREVIEW")|g" \
  -e "s|{{copyright_year}}|$COPYRIGHT_YEAR|g" \
  "$OUTPUT"

# Replace GitHub repository specific markers
for i in $(seq 1 ${#GH_REPOS_LIST[@]}); do
  sed -i \
    -e "s|{{gh_repo_${i}_commits}}|$(escape "${GH_REPOS_COMMITS[((i-1))]}")|g" \
    -e "s|{{gh_repo_${i}_description}}|$(escape "${GH_REPOS_DESCRIPTION[((i-1))]}")|g" \
    -e "s|{{gh_repo_${i}_stars}}|$(escape "${GH_REPOS_STARS[((i-1))]}")|g" \
    "$OUTPUT"
done

# Replace dev.to post specific markers
for i in $(seq 1 ${#DEV_POSTS_LIST[@]}); do
  sed -i \
    -e "s|{{dev_post_${i}_reactions}}|$(escape "${DEV_POSTS_REACTIONS[((i-1))]}")|g" \
    -e "s|{{dev_post_${i}_comments}}|$(escape "${DEV_POSTS_COMMENTS[((i-1))]}")|g" \
    -e "s|{{dev_post_${i}_reading_time}}|$(escape "${DEV_POSTS_READING_TIME[((i-1))]}")|g" \
    "$OUTPUT"
done

# Swap the finished page in atomically
mv "$OUTPUT" index.html
