# Telegram Sender

This project now supports both:

- `send_tg.sh`: local shell script for sending Telegram messages or files
- `docker compose`: a lightweight HTTP API for sending messages or documents

## Local shell usage

The current script still works as before:

```bash
chmod +x ./send_tg.sh
./send_tg.sh -m "hello telegram"
echo "multi-line message" | ./send_tg.sh --stdin
./send_tg.sh -d ./report.txt --caption "daily report"
```

You can also override the built-in config:

```bash
./send_tg.sh -t "123456:ABCDEF" -c "123456789" -m "hello"
```

## Run API with Docker Compose

1. Create an env file:

```bash
cp .env.example .env
```

2. Edit `.env` and set at least:

```bash
TG_BOT_TOKEN=your_bot_token
TG_CHAT_ID=your_default_chat_id
API_KEY=your_api_key
API_PORT=8080
```

3. Start the service:

```bash
docker compose up -d --build
```

4. Open the API docs:

```text
http://localhost:8080/docs
```

## API endpoints

### Health check

```bash
curl http://localhost:8080/health
```

### Send a text message

```bash
curl -X POST http://localhost:8080/send/message \
  -H "Content-Type: application/json" \
  -H "X-API-Key: your_api_key" \
  -d '{
    "message": "hello telegram",
    "parse_mode": "Markdown"
  }'
```

If `TG_CHAT_ID` is not set, pass `chat_id` in the request body.

### Send a document

```bash
curl -X POST http://localhost:8080/send/document \
  -H "X-API-Key: your_api_key" \
  -F "file=@./report.txt" \
  -F "caption=nightly report"
```

If needed, you can also add `chat_id` and `parse_mode` as form fields.
