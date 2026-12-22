let sharp;
try { sharp = require('sharp'); } catch(e) { console.error('[service] sharp load failed:', e.message); }
// Note: all image compositing uses sharp + inline SVG strings, no canvas package needed

async function fetchImageBuffer(url) {
  if (!url || typeof url !== 'string') return null;
  if (url.startsWith('data:image/')) {
    const base64 = url.replace(/^data:image\/\w+;base64,/, '');
    return Buffer.from(base64, 'base64');
  }
  if (!url.startsWith('http://') && !url.startsWith('https://')) return null;
  try {
    const res = await fetch(url, { signal: AbortSignal.timeout(4000) });
    if (!res.ok) return null;
    const arr = await res.arrayBuffer();
    return Buffer.from(arr);
  } catch (err) {
    console.warn('[imageProcessor] Asset fetch skipped:', err.message);
    return null;
  }
}

/**
 * Apply event branding overlay (custom PNG frame, couple names, dates, corporate logo) to an image
 * @param {Buffer} photoBuffer - Original or AI-generated photo
 * @param {Object} branding - Event branding config from DB
 * @returns {Buffer} Branded image buffer
 */
async function applyBrandingOverlay(photoBuffer, branding = {}) {
  if (!sharp || !photoBuffer) return photoBuffer;

  const {
    overlayText = '',
    logoUrl = null,
    frameUrl = null,
    primaryColor = '#ffffff',
    secondaryColor = '#0f172a',
    footerText = '',
    templateNames = '',
    templateHeadline = '',
    templateDate = '',
    showDate = true,
    template = 'classic', // classic | polaroid (strip is handled by createStrip)
    eventName = 'SnapBooth',
  } = branding;

  const photo = sharp(photoBuffer);
  const metadata = await photo.metadata();
  const width = metadata.width || 1024;
  const height = metadata.height || 1024;

  const overlays = [];

  // ── Polaroid template: white border + handwritten-style caption ────────────
  if (template === 'polaroid') {
    const borderSide = Math.round(width * 0.05);
    const borderBottom = Math.round(width * 0.22);  // bigger bottom for caption
    const captionText = templateNames || footerText || templateHeadline || eventName || 'SnapBooth';
    const dateDisplay = templateDate || new Date().toLocaleDateString('en-US', { month: 'long', day: 'numeric', year: 'numeric' });
    const newWidth  = width  + borderSide * 2;
    const newHeight = height + borderSide + borderBottom;

    // Step 1: extend canvas with white polaroid border
    const withBorder = await sharp({
      create: {
        width: newWidth,
        height: newHeight,
        channels: 4,
        background: { r: 255, g: 255, b: 255, alpha: 1 },
      }
    })
      .composite([{ input: photoBuffer, top: borderSide, left: borderSide }])
      .png()
      .toBuffer();

    // Step 2: overlay the caption text as SVG
    const svgCaption = Buffer.from(`<svg width="${newWidth}" height="${newHeight}" xmlns="http://www.w3.org/2000/svg">
      <text
        x="${newWidth / 2}"
        y="${height + borderSide + Math.round(borderBottom * 0.55)}"
        text-anchor="middle" dominant-baseline="middle"
        font-family="Georgia, serif"
        font-style="italic"
        font-size="${Math.round(borderBottom * 0.25)}px"
        fill="#444"
      >${escapeXml(captionText)}</text>
      <text
        x="${newWidth / 2}"
        y="${height + borderSide + Math.round(borderBottom * 0.78)}"
        text-anchor="middle" dominant-baseline="middle"
        font-family="Arial, sans-serif"
        font-size="${Math.round(borderBottom * 0.16)}px"
        fill="#aaa"
      >${escapeXml(dateDisplay)}</text>
    </svg>`);

    const final = await sharp(withBorder)
      .composite([{ input: svgCaption, top: 0, left: 0 }])
      .jpeg({ quality: 95 })
      .toBuffer();

    return final;
  }

  // 1. Custom Transparent PNG Frame Overlay (from Admin Design Hub)
  if (frameUrl) {
    const frameBuf = await fetchImageBuffer(frameUrl);
    if (frameBuf) {
      try {
        const resizedFrame = await sharp(frameBuf)
          .resize(width, height, { fit: 'fill' })
          .png()
          .toBuffer();
        overlays.push({ input: resizedFrame, top: 0, left: 0 });
      } catch (e) {
        console.warn('[imageProcessor] Custom frame composite skipped:', e.message);
      }
    }
  }

  // 2. Corporate / Event Logo Overlay (top-right corner)
  if (logoUrl) {
    const logoBuf = await fetchImageBuffer(logoUrl);
    if (logoBuf) {
      try {
        const logoMaxW = Math.max(64, Math.round(width * 0.16));
        const logoMaxH = Math.max(48, Math.round(height * 0.10));
        const resizedLogo = await sharp(logoBuf)
          .resize(logoMaxW, logoMaxH, { fit: 'inside', withoutEnlargement: true })
          .png()
          .toBuffer();
        const logoMeta = await sharp(resizedLogo).metadata();
        const pad = Math.round(width * 0.03);
        overlays.push({
          input: resizedLogo,
          top: pad,
          left: Math.max(pad, width - (logoMeta.width || logoMaxW) - pad),
        });
      } catch (e) {
        console.warn('[imageProcessor] Logo composite skipped:', e.message);
      }
    }
  }

  // 3. Branded Border + Footer (Couple Names / Event Name / Date) when no full custom PNG frame replaces it
  const primaryCaption = (templateNames || footerText || templateHeadline || '').trim();
  const dateStr = (templateDate || (showDate ? new Date().toLocaleDateString('en-US', {
    month: 'long', day: 'numeric', year: 'numeric'
  }) : '')).trim();

  if (!frameUrl && (primaryCaption || dateStr)) {
    const footerHeight = Math.round(height * 0.09);
    const displayText = primaryCaption || dateStr;
    const subText = primaryCaption && dateStr ? dateStr : '';
    const borderStroke = Math.max(4, Math.round(width * 0.008));

    // Subtle inner branded border
    if (primaryCaption) {
      const svgBorder = `<svg width="${width}" height="${height}" xmlns="http://www.w3.org/2000/svg">
        <rect x="${borderStroke / 2}" y="${borderStroke / 2}" width="${width - borderStroke}" height="${height - borderStroke}"
          fill="none" stroke="${primaryColor}" stroke-width="${borderStroke}" opacity="0.85" />
      </svg>`;
      overlays.push({ input: Buffer.from(svgBorder), top: 0, left: 0 });
    }

    const svgFooter = `
      <svg width="${width}" height="${footerHeight}" xmlns="http://www.w3.org/2000/svg">
        <rect width="${width}" height="${footerHeight}" fill="${primaryColor}" opacity="0.90"/>
        <text 
          x="${width / 2}" 
          y="${subText ? footerHeight * 0.42 : footerHeight * 0.55}" 
          text-anchor="middle" 
          dominant-baseline="middle"
          font-family="Georgia, Arial, sans-serif" 
          font-size="${Math.round(footerHeight * (subText ? 0.36 : 0.42))}px"
          fill="${secondaryColor}"
          font-weight="bold"
        >${escapeXml(displayText)}</text>
        ${subText ? `
        <text 
          x="${width / 2}" 
          y="${footerHeight * 0.76}" 
          text-anchor="middle"
          dominant-baseline="middle"
          font-family="Arial, sans-serif" 
          font-size="${Math.round(footerHeight * 0.24)}px"
          fill="${secondaryColor}"
          opacity="0.82"
        >${escapeXml(subText)}</text>` : ''}
      </svg>`;

    overlays.push({
      input: Buffer.from(svgFooter),
      top: height - footerHeight,
      left: 0,
    });
  }

  // 4. Watermark / event name overlay (top left)
  if (overlayText) {
    const svgWatermark = `
      <svg width="${width}" height="60" xmlns="http://www.w3.org/2000/svg">
        <rect width="${width}" height="60" fill="black" opacity="0.3"/>
        <text 
          x="20" y="38" 
          font-family="Arial, sans-serif" 
          font-size="24px"
          fill="white"
          font-weight="bold"
          opacity="0.9"
        >${escapeXml(overlayText)}</text>
      </svg>`;
    overlays.push({ input: Buffer.from(svgWatermark), top: 0, left: 0 });
  }

  if (overlays.length === 0) return photoBuffer;

  return await photo.composite(overlays).jpeg({ quality: 96 }).toBuffer();
}

/**
 * Create a photo strip (4 photos in vertical strip, classic photobooth style)
 * @param {Buffer[]} photos - Array of 4 photo buffers
 * @param {Object} branding - Branding config
 */
async function createPhotoStrip(photos, branding = {}) {
  // Classic photobooth strip — narrow portrait format (2x6 inch at 300dpi = 600x1800px)
  // Photos are square-ish, 4 stacked vertically with thin gaps and header/footer
  const stripWidth  = 600;   // ~2 inches at 300dpi
  const photoWidth  = 560;   // photo width (20px margin each side)
  const photoHeight = 420;   // 4:3 aspect per photo
  const padding     = 12;    // gap between photos
  const margin      = 20;    // left/right margin
  const headerHeight = 70;
  const footerHeight = 60;

  const totalPhotoArea = photoHeight * 4 + padding * 3;
  const stripHeight = headerHeight + padding + totalPhotoArea + padding + footerHeight;

  const { primaryColor = '#1a1a2e', eventName = 'SnapBooth', footerText = '' } = branding;
  const dateStr = new Date().toLocaleDateString('en-US', { month: 'long', day: 'numeric', year: 'numeric' });

  const svgBase = `<svg width="${stripWidth}" height="${stripHeight}" xmlns="http://www.w3.org/2000/svg">
    <defs>
      <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0%" stop-color="${primaryColor}"/>
        <stop offset="100%" stop-color="${primaryColor}dd"/>
      </linearGradient>
    </defs>
    <rect width="${stripWidth}" height="${stripHeight}" fill="url(#bg)"/>
    <rect x="0" y="0" width="${stripWidth}" height="${headerHeight}" fill="rgba(0,0,0,0.25)"/>
    <text x="${stripWidth/2}" y="${headerHeight/2}" text-anchor="middle" dominant-baseline="middle"
      font-family="Arial, sans-serif" font-size="26px" fill="white" font-weight="900"
      letter-spacing="3">${escapeXml(eventName.toUpperCase())}</text>
    <rect x="0" y="${stripHeight - footerHeight}" width="${stripWidth}" height="${footerHeight}" fill="rgba(0,0,0,0.25)"/>
    <text x="${stripWidth/2}" y="${stripHeight - footerHeight/2}" text-anchor="middle" dominant-baseline="middle"
      font-family="Arial, sans-serif" font-size="16px" fill="rgba(255,255,255,0.85)">
      ${escapeXml(footerText || dateStr)}
    </text>
  </svg>`;

  const compositeInputs = [];

  for (let i = 0; i < Math.min(photos.length, 4); i++) {
    const resized = await sharp(photos[i])
      .resize(photoWidth, photoHeight, { fit: 'cover', position: 'center' })
      .jpeg({ quality: 92 })
      .toBuffer();

    compositeInputs.push({
      input: resized,
      top: headerHeight + padding + i * (photoHeight + padding),
      left: margin,
    });
  }

  // If fewer than 4 photos, fill remaining slots with a dark placeholder
  for (let i = photos.length; i < 4; i++) {
    const placeholderSvg = `<svg width="${photoWidth}" height="${photoHeight}" xmlns="http://www.w3.org/2000/svg">
      <rect width="${photoWidth}" height="${photoHeight}" fill="rgba(0,0,0,0.3)"/>
      <text x="${photoWidth/2}" y="${photoHeight/2}" text-anchor="middle" dominant-baseline="middle"
        font-family="Arial" font-size="18px" fill="rgba(255,255,255,0.3)">📸</text>
    </svg>`;
    compositeInputs.push({
      input: Buffer.from(placeholderSvg),
      top: headerHeight + padding + i * (photoHeight + padding),
      left: margin,
    });
  }

  return await sharp(Buffer.from(svgBase))
    .composite(compositeInputs)
    .jpeg({ quality: 95 })
    .toBuffer();
}

/**
 * Create a polaroid-style single photo
 */
async function createPolaroid(photoBuffer, caption = '', branding = {}) {
  const photoWidth = 800;
  const photoHeight = 600;
  const borderSize = 20;
  const bottomBorder = 100;

  const polaroidWidth = photoWidth + borderSize * 2;
  const polaroidHeight = photoHeight + borderSize + bottomBorder;

  const resizedPhoto = await sharp(photoBuffer)
    .resize(photoWidth, photoHeight, { fit: 'cover' })
    .jpeg({ quality: 90 })
    .toBuffer();

  const svgFrame = `
    <svg width="${polaroidWidth}" height="${polaroidHeight}" xmlns="http://www.w3.org/2000/svg">
      <rect width="${polaroidWidth}" height="${polaroidHeight}" fill="white" rx="4"/>
      <rect x="1" y="1" width="${polaroidWidth - 2}" height="${polaroidHeight - 2}" 
            fill="none" stroke="#e0e0e0" stroke-width="1" rx="4"/>
      <text 
        x="${polaroidWidth / 2}" y="${photoHeight + borderSize + 55}"
        text-anchor="middle" dominant-baseline="middle"
        font-family="'Courier New', monospace" font-size="22px"
        fill="#333"
      >${escapeXml(caption)}</text>
    </svg>`;

  return await sharp(Buffer.from(svgFrame))
    .composite([{ input: resizedPhoto, top: borderSize, left: borderSize }])
    .jpeg({ quality: 95 })
    .toBuffer();
}

function escapeXml(text) {
  return String(text)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}


/**
 * Apply beauty mode — skin smoothing using blur+sharpen pipeline
 * @param {Buffer} photoBuffer 
 * @param {number} level — 0 to 10 (default 5)
 */
async function applyBeautyMode(photoBuffer, level = 5) {
  if (!sharp || level === 0) return photoBuffer;
  const strength = Math.min(10, Math.max(0, level));
  const blurSigma = 0.3 + (strength / 10) * 1.2;  // 0.3 – 1.5
  const sharpSigma = 0.5 + (strength / 10) * 0.8;  // 0.5 – 1.3
  // Slight brightness boost + soft blur + sharpen edges = skin smoothing effect
  return await sharp(photoBuffer)
    .modulate({ brightness: 1.02, saturation: 1.05 })
    .blur(blurSigma)
    .sharpen({ sigma: sharpSigma, m1: 0.3, m2: 0.1 })
    .jpeg({ quality: 94 })
    .toBuffer();
}


/**
 * Apply frame/border PNG overlay on top of image
 */
async function applyFrameOverlay(photoBuffer, frameUrl) {
  if (!frameUrl) return photoBuffer;
  
  try {
    const fetch = require('node-fetch');
    const sharp = require('sharp');
    
    // Download frame PNG
    const frameRes = await fetch(frameUrl);
    if (!frameRes.ok) return photoBuffer;
    
    const frameBuffer = await frameRes.buffer();
    
    // Get photo dimensions
    const metadata = await sharp(photoBuffer).metadata();
    
    // Composite frame on top
    return await sharp(photoBuffer)
      .composite([{
        input: frameBuffer,
        top: 0,
        left: 0
      }])
      .toBuffer();
  } catch (err) {
    console.error('Frame overlay failed:', err);
    return photoBuffer; // Return original if frame fails
  }
}

/**
 * Apply Celebrity Glam Filter — high-contrast skin-smoothing & tone mapping
 * @param {Buffer} photoBuffer
 * @param {Object} options — { mode: 'kardashian_bw' | 'hollywood_glow', intensity: number }
 */
async function applyGlamFilter(photoBuffer, options = {}) {
  if (!sharp) return photoBuffer;
  const mode = options.mode || 'kardashian_bw';
  const intensity = Math.min(10, Math.max(1, Number(options.intensity || 8)));

  const blurSigma = 0.4 + (intensity / 10) * 1.4;
  const sharpSigma = 0.6 + (intensity / 10) * 1.0;

  if (mode === 'hollywood_glow') {
    // Warm Hollywood Champagne Glow: lifted highlights, gentle warm modulation, porcelain skin
    return await sharp(photoBuffer)
      .modulate({
        brightness: 1.05 + (intensity / 10) * 0.05,
        saturation: 1.12,
      })
      .blur(blurSigma)
      .sharpen({ sigma: sharpSigma, m1: 0.4, m2: 0.15 })
      .gamma(1.05)
      .jpeg({ quality: 95 })
      .toBuffer();
  }

  // Signature Kardashian B&W: high-contrast monochrome, porcelain skin, deep blacks, radiant highlights
  return await sharp(photoBuffer)
    .grayscale()
    .linear(1.15 + (intensity / 10) * 0.15, -12)
    .modulate({
      brightness: 1.04,
    })
    .blur(blurSigma)
    .sharpen({ sigma: sharpSigma, m1: 0.45, m2: 0.1 })
    .jpeg({ quality: 96 })
    .toBuffer();
}

module.exports = {
  applyBrandingOverlay,
  applyFrameOverlay,
  createPhotoStrip,
  createPolaroid,
  applyBeautyMode,
  applyGlamFilter,
};
