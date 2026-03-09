#!/usr/bin/env python3

import os
from typing import Any

import requests
from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, UploadFile
from pydantic import BaseModel, Field


APP_NAME = "telegram-sender-api"
TELEGRAM_TIMEOUT_SECONDS = 30
TELEGRAM_UPLOAD_TIMEOUT_SECONDS = 60

app = FastAPI(title="Telegram Sender API", version="1.0.0")


class MessageRequest(BaseModel):
    message: str = Field(..., min_length=1, description="Text to send to Telegram")
    chat_id: str | None = Field(
        default=None,
        description="Optional chat ID override. Falls back to TG_CHAT_ID.",
    )
    parse_mode: str | None = Field(
        default=None,
        description="Telegram parse mode, for example Markdown or HTML.",
    )


def require_api_key(x_api_key: str | None = Header(default=None)) -> None:
    expected_api_key = os.getenv("API_KEY", "").strip()
    if expected_api_key and x_api_key != expected_api_key:
        raise HTTPException(status_code=401, detail="Invalid API key")


def require_bot_token() -> str:
    bot_token = os.getenv("TG_BOT_TOKEN", "").strip()
    if not bot_token:
        raise HTTPException(status_code=500, detail="TG_BOT_TOKEN is not configured")
    return bot_token


def resolve_chat_id(chat_id: str | None) -> str:
    effective_chat_id = (chat_id or os.getenv("TG_CHAT_ID", "")).strip()
    if not effective_chat_id:
        raise HTTPException(
            status_code=400,
            detail="chat_id is required; set TG_CHAT_ID or pass chat_id in the request",
        )
    return effective_chat_id


def handle_telegram_response(response: requests.Response) -> dict[str, Any]:
    try:
        payload = response.json()
    except ValueError as exc:
        raise HTTPException(
            status_code=502,
            detail=f"Telegram API returned a non-JSON response with status {response.status_code}",
        ) from exc

    if response.status_code >= 400 or not payload.get("ok"):
        description = payload.get("description", "Telegram API request failed")
        raise HTTPException(status_code=502, detail=description)

    return payload


def post_to_telegram(
    method: str,
    *,
    data: dict[str, str],
    files: dict[str, tuple[str, bytes, str]] | None = None,
    timeout: int = TELEGRAM_TIMEOUT_SECONDS,
) -> dict[str, Any]:
    bot_token = require_bot_token()
    url = f"https://api.telegram.org/bot{bot_token}/{method}"

    try:
        response = requests.post(url, data=data, files=files, timeout=timeout)
    except requests.RequestException as exc:
        raise HTTPException(
            status_code=502,
            detail=f"Failed to reach Telegram API: {exc}",
        ) from exc

    return handle_telegram_response(response)


@app.get("/")
def root() -> dict[str, str]:
    return {
        "service": APP_NAME,
        "health": "/health",
        "docs": "/docs",
    }


@app.get("/health")
def health() -> dict[str, Any]:
    return {
        "status": "ok",
        "service": APP_NAME,
        "bot_token_configured": bool(os.getenv("TG_BOT_TOKEN", "").strip()),
        "default_chat_id_configured": bool(os.getenv("TG_CHAT_ID", "").strip()),
        "api_key_enabled": bool(os.getenv("API_KEY", "").strip()),
    }


@app.post("/send/message", dependencies=[Depends(require_api_key)])
def send_message(request: MessageRequest) -> dict[str, Any]:
    data = {
        "chat_id": resolve_chat_id(request.chat_id),
        "text": request.message,
    }
    if request.parse_mode:
        data["parse_mode"] = request.parse_mode

    return post_to_telegram("sendMessage", data=data)


@app.post("/send/document", dependencies=[Depends(require_api_key)])
async def send_document(
    file: UploadFile = File(...),
    caption: str | None = Form(default=None),
    chat_id: str | None = Form(default=None),
    parse_mode: str | None = Form(default=None),
) -> dict[str, Any]:
    filename = file.filename or "upload.bin"
    content_type = file.content_type or "application/octet-stream"
    content = await file.read()
    await file.close()

    if not content:
        raise HTTPException(status_code=400, detail="Uploaded file is empty")

    data = {"chat_id": resolve_chat_id(chat_id)}
    if caption:
        data["caption"] = caption
    if parse_mode:
        data["parse_mode"] = parse_mode

    files = {"document": (filename, content, content_type)}
    return post_to_telegram(
        "sendDocument",
        data=data,
        files=files,
        timeout=TELEGRAM_UPLOAD_TIMEOUT_SECONDS,
    )
