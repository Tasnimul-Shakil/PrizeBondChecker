/**
 * Automatic Bangladesh Bank ৳100 Prize Bond Draw Sync Script
 *
 * Checks https://www.bb.org.bd/investfacility/prizebond/ for newly published
 * official quarterly draw PDFs, parses the 46 winning 7-digit serial numbers,
 * validates the result, prunes to the statutory 2-year window (8 draws), and
 * writes both:
 *   - data/draws_endpoint.json      (served via GitHub Raw to mobile app)
 *   - assets/data/draws_history.json (bundled offline fallback)
 *
 * Usage:
 *   node scripts/auto_sync_bb.js
 *
 * Exit codes:
 *   0 = completed cleanly (whether new draws were found or already up to date)
 */

const fs = require('fs');
const path = require('path');
const https = require('https');
const { updateDrawDatabase } = require('./sync_draws_pipeline');

const DATA_FILE = path.join(__dirname, '..', 'data', 'draws_endpoint.json');

const BN_DIGIT_MAP = {
  '০': '0',
  '১': '1',
  '২': '2',
  '৩': '3',
  '৪': '4',
  '৫': '5',
  '৬': '6',
  '৭': '7',
  '৮': '8',
  '৯': '9',
};

function bnToEnDigits(str) {
  return String(str).replace(/[০-৯]/g, (d) => BN_DIGIT_MAP[d] || d);
}

function getOrdinal(n) {
  const mod100 = n % 100;
  if (mod100 >= 11 && mod100 <= 13) return `${n}th`;
  switch (n % 10) {
    case 1:
      return `${n}st`;
    case 2:
      return `${n}nd`;
    case 3:
      return `${n}rd`;
    default:
      return `${n}th`;
  }
}

/**
 * Estimates expected quarterly draw date given the previous draw date.
 * Official draws occur around Jan 31, Apr 30, Jul 31, Oct 31.
 */
function estimateNextDrawDate(prevDateStr) {
  const prev = new Date(`${prevDateStr}T00:00:00Z`);
  if (Number.isNaN(prev.getTime())) {
    return new Date().toISOString().substring(0, 10);
  }
  const month = prev.getUTCMonth(); // 0-indexed
  let year = prev.getUTCFullYear();
  let nextMonthDay;

  if (month <= 1) {
    // Previous was Jan/Feb -> Apr 30
    nextMonthDay = '04-30';
  } else if (month <= 4) {
    // Previous was Apr/May -> Jul 31
    nextMonthDay = '07-31';
  } else if (month <= 7) {
    // Previous was Jul/Aug -> Oct 31
    nextMonthDay = '10-31';
  } else {
    // Previous was Oct/Nov -> Jan 31 next year
    year += 1;
    nextMonthDay = '01-31';
  }

  return `${year}-${nextMonthDay}`;
}

/**
 * Downloads a URL into a Buffer, following HTTP redirects.
 */
function downloadBuffer(url, redirectsLeft = 5) {
  return new Promise((resolve, reject) => {
    const req = https.get(
      url,
      {
        headers: {
          'User-Agent': 'PrizeBondChecker-AutoSync/1.0 (+https://github.com/Tasnimul-Shakil/PriceBondChecker)',
          Accept: 'application/pdf,*/*',
        },
        timeout: 20000,
        rejectUnauthorized: false, // Bangladesh Bank occasionally serves incomplete cert chains
      },
      (res) => {
        if (
          res.statusCode >= 300 &&
          res.statusCode < 400 &&
          res.headers.location &&
          redirectsLeft > 0
        ) {
          const nextUrl = new URL(res.headers.location, url).toString();
          res.resume();
          resolve(downloadBuffer(nextUrl, redirectsLeft - 1));
          return;
        }

        if (res.statusCode !== 200) {
          res.resume();
          reject(new Error(`HTTP ${res.statusCode}`));
          return;
        }

        const chunks = [];
        res.on('data', (chunk) => chunks.push(chunk));
        res.on('end', () => resolve(Buffer.concat(chunks)));
      }
    );

    req.on('timeout', () => {
      req.destroy(new Error('Request timed out'));
    });
    req.on('error', reject);
  });
}

function isValidPdfBuffer(buf) {
  return buf && buf.length > 1000 && buf.subarray(0, 4).toString('ascii') === '%PDF';
}

/**
 * Attempts to extract draw date (YYYY-MM-DD) from parsed PDF text.
 */
function extractDrawDate(text, fallbackDate) {
  const normalized = bnToEnDigits(text);
  // Look for DD/MM/YYYY or DD-MM-YYYY or DD.MM.YYYY
  const dmyMatch = normalized.match(/\b(\d{1,2})[\/\-\.](\d{1,2})[\/\-\.](20\d{2})\b/);
  if (dmyMatch) {
    const day = dmyMatch[1].padStart(2, '0');
    const month = dmyMatch[2].padStart(2, '0');
    const year = dmyMatch[3];
    const dNum = Number(day);
    const mNum = Number(month);
    if (mNum >= 1 && mNum <= 12 && dNum >= 1 && dNum <= 31) {
      return `${year}-${month}-${day}`;
    }
  }
  return fallbackDate;
}

/**
 * Parses Bangladesh Bank draw PDF text into structured prize tiers.
 * Supports:
 * 1. Bijoy ASCII encoding used in official BB PDFs (`1g cyi¯‹vi`, `2q`, `3q`, `4_©`, `5g`)
 * 2. Unicode Bengali / English fallback (strict ordered 46-number extraction)
 */
function parseDrawText(rawText, drawNo, fallbackDate) {
  const text = bnToEnDigits(rawText);
  const drawDate = extractDrawDate(text, fallbackDate);

  // Strategy 1: Bijoy section markers (official bb.org.bd PDF format)
  const p1Match = text.match(/1g\s*cyi[^\n\r]*?(\d{7})/);
  const p2Match = text.match(/2q\s*cyi[^\n\r]*?(\d{7})/);
  const p3Idx = text.search(/3q\s*cyi/);
  const p4Idx = text.search(/4_©\s*cyi|4_[^\s]*\s*cyi/);
  const p5Idx = text.search(/5g\s*cyi/);

  if (p1Match && p2Match && p3Idx !== -1 && p4Idx !== -1 && p5Idx !== -1) {
    const p3Text = text.substring(p3Idx, p4Idx);
    const p4Text = text.substring(p4Idx, p5Idx);
    const p5Text = text.substring(p5Idx);

    const thirdPrize = [...p3Text.matchAll(/\b\d{7}\b/g)].map((m) => m[0]);
    const fourthPrize = [...p4Text.matchAll(/\b\d{7}\b/g)].map((m) => m[0]);
    const fifthPrize = [...p5Text.matchAll(/\b\d{7}\b/g)].map((m) => m[0]).slice(0, 40);

    if (thirdPrize.length === 2 && fourthPrize.length === 2 && fifthPrize.length === 40) {
      return {
        draw_no: drawNo,
        draw_date: drawDate,
        prizes: {
          '1st': [p1Match[1]],
          '2nd': [p2Match[1]],
          '3rd': thirdPrize,
          '4th': fourthPrize,
          '5th': fifthPrize,
        },
      };
    }
  }

  // Strategy 2: Unicode Bengali / English ordered extraction
  // Official BB draw PDFs always list exactly 46 unique 7-digit serial numbers:
  // 1 (1st) + 1 (2nd) + 2 (3rd) + 2 (4th) + 40 (5th)
  const allNumbers = [...text.matchAll(/\b\d{7}\b/g)].map((m) => m[0]);
  const uniqueNumbers = [];
  const seen = new Set();
  for (const num of allNumbers) {
    if (!seen.has(num)) {
      seen.add(num);
      uniqueNumbers.push(num);
    }
  }

  if (uniqueNumbers.length >= 46) {
    const selected = uniqueNumbers.slice(0, 46);
    return {
      draw_no: drawNo,
      draw_date: drawDate,
      prizes: {
        '1st': [selected[0]],
        '2nd': [selected[1]],
        '3rd': selected.slice(2, 4),
        '4th': selected.slice(4, 6),
        '5th': selected.slice(6, 46),
      },
    };
  }

  throw new Error(
    `Draw #${drawNo}: Could not extract valid 46 winning numbers (found ${uniqueNumbers.length})`
  );
}

function validateParsedDraw(draw) {
  const { prizes } = draw;
  const countsValid =
    prizes['1st']?.length === 1 &&
    prizes['2nd']?.length === 1 &&
    prizes['3rd']?.length === 2 &&
    prizes['4th']?.length === 2 &&
    prizes['5th']?.length === 40;

  if (!countsValid) {
    throw new Error(`Draw #${draw.draw_no}: Invalid prize tier counts`);
  }

  const all = [
    ...prizes['1st'],
    ...prizes['2nd'],
    ...prizes['3rd'],
    ...prizes['4th'],
    ...prizes['5th'],
  ];

  for (const n of all) {
    if (!/^\d{7}$/.test(n)) {
      throw new Error(`Draw #${draw.draw_no}: Invalid serial format "${n}"`);
    }
  }
}

async function fetchPdfText(buf) {
  const pdfParsePkg = require('./node_modules/pdf-parse');
  if (pdfParsePkg.PDFParse) {
    const parser = new pdfParsePkg.PDFParse({ data: buf });
    const res = await parser.getText();
    return res.text || '';
  }
  const res = await pdfParsePkg(buf);
  return res.text || '';
}

async function checkAndSyncNewDraws() {
  if (!fs.existsSync(DATA_FILE)) {
    throw new Error(`Missing data file: ${DATA_FILE}`);
  }

  const currentData = JSON.parse(fs.readFileSync(DATA_FILE, 'utf8'));
  let latestNo = currentData.latest_draw_no || 0;
  let lastDate = currentData.draws?.[0]?.draw_date || '2026-01-31';

  console.log(`=== Bangladesh Bank Auto-Sync Check ===`);
  console.log(`Current latest draw in repo: #${latestNo} (${lastDate})`);

  let addedCount = 0;

  // Check up to 3 consecutive upcoming draws in case multiple draws were missed
  for (let offset = 1; offset <= 3; offset++) {
    const candidateNo = latestNo + 1;
    const ord = getOrdinal(candidateNo);
    const candidateUrls = [
      `https://www.bb.org.bd/investfacility/prizebond/${ord}draw.pdf`,
      `https://www.bb.org.bd/investfacility/prizebond/${candidateNo}thdraw.pdf`,
    ];

    let foundBuf = null;
    let foundUrl = null;

    for (const url of candidateUrls) {
      try {
        console.log(`Checking ${url} ...`);
        const buf = await downloadBuffer(url);
        if (isValidPdfBuffer(buf)) {
          foundBuf = buf;
          foundUrl = url;
          break;
        }
      } catch (err) {
        console.log(`  -> Not available (${err.message})`);
      }
    }

    if (!foundBuf) {
      console.log(`No PDF published yet for Draw #${candidateNo}. Stopping check.`);
      break;
    }

    console.log(`✅ Found new official PDF for Draw #${candidateNo}: ${foundUrl}`);
    const text = await fetchPdfText(foundBuf);
    const fallbackDate = estimateNextDrawDate(lastDate);
    const parsedDraw = parseDrawText(text, candidateNo, fallbackDate);
    validateParsedDraw(parsedDraw);

    updateDrawDatabase(parsedDraw);
    latestNo = candidateNo;
    lastDate = parsedDraw.draw_date;
    addedCount++;
  }

  if (addedCount === 0) {
    console.log(`\nℹ️ Already up to date. No new Bangladesh Bank draw found after #${latestNo}.`);
  } else {
    console.log(`\n🎉 Successfully synced ${addedCount} new draw(s). Latest draw is now #${latestNo}.`);
  }
}

if (require.main === module) {
  checkAndSyncNewDraws().catch((err) => {
    console.error(`Auto-sync failed: ${err.message}`);
    process.exit(1);
  });
}

module.exports = {
  getOrdinal,
  estimateNextDrawDate,
  parseDrawText,
  validateParsedDraw,
};
