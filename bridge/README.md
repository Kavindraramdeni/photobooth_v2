# SnapBooth Local Hardware Bridge

Lightweight, zero-dependency companion server (like *LumaBooth Assistant*) that connects **USB DNP / dye-sub printers** and **USB DSLR cameras** to your **SnapBooth iPad app** over local Wi-Fi.

## Quick Start

```bash
cd bridge
npm start
```

Optional environment variables:
- `BRIDGE_PORT` (default: `4000`)
- `PRINTER_NAME` (e.g., `DNP DS620A`)

Then on your iPad inside **SnapBooth → Printer Setup**:
1. Select **Local DNP USB Bridge**
2. Enter the URL printed in the terminal (e.g., `http://192.168.1.50:4000/print`)

## Endpoints
- `GET /health` — Check bridge status & local IP
- `GET /printers` — List connected printers
- `POST /print` — Print JPEG (`{ imageBase64, copies, printer }`)
- `POST /camera/capture` — Trigger USB DSLR via `gphoto2` (Linux / Raspberry Pi / macOS)
