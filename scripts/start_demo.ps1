# Local demo launcher: PostgreSQL in Docker, API on 8010, worker in a separate window.
param([int]$Port = 8010)

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

function Require($name, $hint) {
  if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
    throw "$name не найден. $hint"
  }
}

Require 'uv' 'Установите uv: https://docs.astral.sh/uv/'
Require 'docker' 'Установите Docker Desktop и запустите его.'
Require 'python' 'Установите Python 3.12.'

if (-not (Test-Path '.env')) {
  Write-Host 'Создаю .env с локальными секретами…'
  python scripts/setup_local.py
}

$envText = Get-Content .env -Raw
$add = @()
if ($envText -notmatch 'AGRO_KZ_BUNDLE_DIR') { $add += 'AGRO_KZ_BUNDLE_DIR=webapp/models/active' }
if ($envText -notmatch 'AGRO_KNOWLEDGE_PATH') { $add += 'AGRO_KNOWLEDGE_PATH=webapp/knowledge.json' }
if ($envText -notmatch 'AGRO_ENVIRONMENT') { $add += 'AGRO_ENVIRONMENT=development' }
if ($add.Count -gt 0) {
  Add-Content .env ("`n" + ($add -join "`n"))
}

if (-not (Test-Path 'webapp/models/active/manifest.json')) {
  throw 'Нет KZ-бандла: положите manifest.json и *.onnx в webapp/models/active (они есть в архиве).'
}

Write-Host 'Запускаю PostgreSQL…'
docker compose up -d db

Write-Host 'Ставлю Python-зависимости и применяю миграции…'
uv sync --frozen
uv run alembic upgrade head

$ip = (Get-NetIPAddress -AddressFamily IPv4 |
  Where-Object { $_.IPAddress -notmatch '^127\.' -and $_.PrefixOrigin -ne 'WellKnown' } |
  Select-Object -First 1).IPAddress
if (-not $ip) { $ip = '127.0.0.1' }

Write-Host 'Открываю API и worker в отдельных окнах…'
Start-Process powershell -ArgumentList '-NoExit', '-Command', "Set-Location '$PWD'; uv run uvicorn agrovision.asgi:app --host 0.0.0.0 --port $Port --no-access-log"
Start-Process powershell -ArgumentList '-NoExit', '-Command', "Set-Location '$PWD'; uv run python -m agrovision.assessments.worker"

Write-Host ''
Write-Host "Готово. В приложении на телефоне укажите адрес API: http://${ip}:${Port}"
Write-Host 'Телефон и компьютер должны быть в одной Wi-Fi. Порт 8010 разрешите в firewall.'
Write-Host 'Первый анализ может занять до минуты: worker загружает ONNX-модели.'
