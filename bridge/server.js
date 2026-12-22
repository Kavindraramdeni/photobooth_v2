/**
 * SnapBooth Local Hardware Bridge (Zero dependencies)
 * Runs on a Raspberry Pi or Windows mini-PC inside the booth to connect:
 *  - USB DNP / Dye-Sub Printers (via CUPS `lp` on Linux/macOS or PowerShell Print on Windows)
 *  - USB DSLR / Mirrorless Cameras (via `gphoto2` on Linux/macOS)
 *
 * iPad App connects over local Wi-Fi:
 *   GET  /health          -> bridge status & local IP
 *   GET  /printers        -> list detected printers
 *   POST /print           -> { copies, imageBase64, printer }
 *   POST /camera/capture  -> captures high-res JPEG from USB DSLR via gphoto2
 */

const http = require('http');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFile } = require('child_process');

const PORT = Number(process.env.BRIDGE_PORT || 4000);
const DEFAULT_PRINTER = process.env.PRINTER_NAME || '';
const TEMP_DIR = path.join(os.tmpdir(), 'snapbooth-bridge');
fs.mkdirSync(TEMP_DIR, { recursive: true });

function sendJSON(res, status, data) {
  const body = JSON.stringify(data);
  res.writeHead(status, {
    'Content-Type': 'application/json',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Content-Type',
  });
  res.end(body);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

function getLocalIPs() {
  const ips = [];
  for (const ifaces of Object.values(os.networkInterfaces())) {
    for (const iface of ifaces || []) {
      if (iface.family === 'IPv4' && !iface.internal) ips.push(iface.address);
    }
  }
  return ips;
}

function printFile(filePath, copies, printerName) {
  return new Promise((resolve, reject) => {
    const safeCopies = Math.max(1, Math.min(Number(copies) || 1, 10));
    if (process.platform === 'win32') {
      const targetPrinter = printerName || DEFAULT_PRINTER;
      const psScript = targetPrinter
        ? `1..${safeCopies} | ForEach-Object { Start-Process -FilePath '${filePath.replace(/'/g, "''")}' -Verb PrintTo -ArgumentList '${targetPrinter.replace(/'/g, "''")}' }`
        : `1..${safeCopies} | ForEach-Object { Start-Process -FilePath '${filePath.replace(/'/g, "''")}' -Verb Print }`;
      execFile('powershell.exe', ['-NoProfile', '-Command', psScript], (err) => {
        if (err) return reject(err);
        resolve();
      });
    } else {
      const args = ['-n', String(safeCopies)];
      if (printerName || DEFAULT_PRINTER) args.push('-d', printerName || DEFAULT_PRINTER);
      args.push(filePath);
      execFile('lp', args, (err) => {
        if (err) return reject(err);
        resolve();
      });
    }
  });
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'Content-Type',
      'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
    });
    return res.end();
  }

  if (req.method === 'GET' && req.url === '/health') {
    return sendJSON(res, 200, {
      ok: true,
      platform: process.platform,
      defaultPrinter: DEFAULT_PRINTER || 'system-default',
      urls: getLocalIPs().map((ip) => `http://${ip}:${PORT}`),
    });
  }

  if (req.method === 'GET' && req.url === '/printers') {
    if (process.platform === 'win32') {
      return execFile(
        'powershell.exe',
        ['-NoProfile', '-Command', 'Get-Printer | Select-Object -ExpandProperty Name'],
        (err, stdout) => {
          if (err) return sendJSON(res, 500, { error: err.message });
          const printers = stdout.split(/\r?\n/).map((s) => s.trim()).filter(Boolean);
          sendJSON(res, 200, { printers });
        }
      );
    }
    return execFile('lpstat', ['-a'], (err, stdout) => {
      if (err) return sendJSON(res, 200, { printers: [], note: 'CUPS lpstat not available' });
      const printers = stdout.split(/\r?\n/).map((l) => l.split(' ')[0]).filter(Boolean);
      sendJSON(res, 200, { printers });
    });
  }

  if (req.method === 'POST' && req.url === '/print') {
    try {
      const raw = await readBody(req);
      const { imageBase64, copies = 1, printer = '' } = JSON.parse(raw || '{}');
      if (!imageBase64) return sendJSON(res, 400, { error: 'imageBase64 is required' });

      const outFile = path.join(TEMP_DIR, `print-${Date.now()}.jpg`);
      fs.writeFileSync(outFile, Buffer.from(imageBase64, 'base64'));
      await printFile(outFile, copies, printer);

      return sendJSON(res, 200, { success: true, copies, file: outFile });
    } catch (err) {
      return sendJSON(res, 500, { error: err.message });
    }
  }

  if (req.method === 'POST' && req.url === '/camera/capture') {
    if (process.platform === 'win32') {
      return sendJSON(res, 501, { error: 'USB gphoto2 capture requires Raspberry Pi / Linux / macOS.' });
    }
    const outFile = path.join(TEMP_DIR, `dslr-${Date.now()}.jpg`);
    return execFile(
      'gphoto2',
      ['--capture-image-and-download', '--force-overwrite', '--filename', outFile],
      (err) => {
        if (err) return sendJSON(res, 500, { error: err.message });
        try {
          const imageBase64 = fs.readFileSync(outFile).toString('base64');
          fs.unlinkSync(outFile);
          sendJSON(res, 200, { success: true, imageBase64 });
        } catch (readErr) {
          sendJSON(res, 500, { error: readErr.message });
        }
      }
    );
  }

  sendJSON(res, 404, { error: 'Not found' });
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`SnapBooth Hardware Bridge running on port ${PORT}`);
  for (const ip of getLocalIPs()) {
    console.log(`  iPad Bridge URL: http://${ip}:${PORT}/print`);
  }
});
