#!/usr/bin/env bash

set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  Send text:
    ./send_tg.sh -m "hello telegram"
    ./send_tg.sh --stdin

  Send file:
    ./send_tg.sh -d ./report.txt
    ./send_tg.sh -d ./report.txt --caption "daily report"

Options:
  -m, --message <text>      Message text to send
  --stdin                   Read message text from stdin
  -d, --document <path>     Send a document/file
  --caption <text>          Caption for the document
  -t, --token <token>       Telegram bot token
  -c, --chat-id <chat_id>   Telegram chat ID
  -p, --parse-mode <mode>   Parse mode: Markdown or HTML
  -h, --help                Show help

Environment variables:
  TG_BOT_TOKEN              Override the built-in bot token
  TG_CHAT_ID                Override the built-in chat ID

Examples:
  export TG_BOT_TOKEN="123456:ABCDEF"
  export TG_CHAT_ID="123456789"
  ./send_tg.sh -m "hello"
  echo "multi-line message" | ./send_tg.sh --stdin
  ./send_tg.sh -d ./backup.zip --caption "backup file"
EOF
}

require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Missing required command: $cmd" >&2
    exit 1
  fi
}

fail() {
  echo "$1" >&2
  exit 1
}

# Standalone script config.
DEFAULT_BOT_TOKEN="8103928777:AAGIr5I8HfOIVtEAs_bgslxQK3woT63jPWo"
DEFAULT_CHAT_ID="1034481140"

BOT_TOKEN="${TG_BOT_TOKEN:-$DEFAULT_BOT_TOKEN}"
CHAT_ID="${TG_CHAT_ID:-$DEFAULT_CHAT_ID}"
MESSAGE=""
DOCUMENT=""
CAPTION=""
PARSE_MODE=""
USE_STDIN="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    -m|--message)
      [[ $# -ge 2 ]] || fail "Missing value for $1"
      MESSAGE="$2"
      shift 2
      ;;
    --stdin)
      USE_STDIN="true"
      shift
      ;;
    -d|--document)
      [[ $# -ge 2 ]] || fail "Missing value for $1"
      DOCUMENT="$2"
      shift 2
      ;;
    --caption)
      [[ $# -ge 2 ]] || fail "Missing value for $1"
      CAPTION="$2"
      shift 2
      ;;
    -t|--token)
      [[ $# -ge 2 ]] || fail "Missing value for $1"
      BOT_TOKEN="$2"
      shift 2
      ;;
    -c|--chat-id)
      [[ $# -ge 2 ]] || fail "Missing value for $1"
      CHAT_ID="$2"
      shift 2
      ;;
    -p|--parse-mode)
      [[ $# -ge 2 ]] || fail "Missing value for $1"
      PARSE_MODE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      fail "Unknown option: $1"
      ;;
  esac
done

require_cmd curl

[[ -n "$BOT_TOKEN" ]] || fail "Telegram bot token is required. Edit DEFAULT_BOT_TOKEN or use -t/TG_BOT_TOKEN."
[[ -n "$CHAT_ID" ]] || fail "Telegram chat ID is required. Edit DEFAULT_CHAT_ID or use -c/TG_CHAT_ID."

if [[ "$USE_STDIN" == "true" ]]; then
  MESSAGE="$(cat)"
fi

if [[ -z "$MESSAGE" && -z "$DOCUMENT" ]]; then
  usage
  fail "Provide a message or a document to send."
fi

API_BASE="https://api.telegram.org/bot${BOT_TOKEN}"

send_text() {
  local response
  local -a args

  args=(
    -fsS
    -X POST
    "${API_BASE}/sendMessage"
    --data-urlencode "chat_id=${CHAT_ID}"
    --data-urlencode "text=${MESSAGE}"
  )

  if [[ -n "$PARSE_MODE" ]]; then
    args+=(--data-urlencode "parse_mode=${PARSE_MODE}")
  fi

  response="$(curl "${args[@]}")"

  if [[ "$response" != *'"ok":true'* ]]; then
    echo "$response" >&2
    exit 1
  fi

  echo "Message sent successfully."
}

send_document() {
  local response
  local -a args

  [[ -f "$DOCUMENT" ]] || fail "Document not found: $DOCUMENT"

  args=(
    -fsS
    -X POST
    "${API_BASE}/sendDocument"
    -F "chat_id=${CHAT_ID}"
    -F "document=@${DOCUMENT}"
  )

  if [[ -n "$CAPTION" ]]; then
    args+=(-F "caption=${CAPTION}")
  fi

  if [[ -n "$PARSE_MODE" ]]; then
    args+=(-F "parse_mode=${PARSE_MODE}")
  fi

  response="$(curl "${args[@]}")"

  if [[ "$response" != *'"ok":true'* ]]; then
    echo "$response" >&2
    exit 1
  fi

  echo "Document sent successfully."
}

if [[ -n "$DOCUMENT" ]]; then
  send_document
else
  send_text
fi
