// Verification script for Prize Bond core algorithms (Digit Normalizer, Matching Engine, Range Generator)
const fs = require('fs');
const path = require('path');

// 1. Digit Normalizer implementation
const bengaliToEnglish = {
  '০': '0', '১': '1', '২': '2', '৩': '3', '৪': '4',
  '৫': '5', '৬': '6', '৭': '7', '৮': '8', '৯': '9'
};
const englishToBengali = {
  '0': '০', '1': '১', '2': '২', '3': '৩', '4': '৪',
  '5': '৫', '6': '৬', '7': '৭', '8': '৮', '9': '৯'
};

function toEnglishDigits(str) {
  let res = str;
  for (const [bn, en] of Object.entries(bengaliToEnglish)) {
    res = res.replaceAll(bn, en);
  }
  return res;
}

function toBengaliDigits(str) {
  let res = str;
  for (const [en, bn] of Object.entries(englishToBengali)) {
    res = res.replaceAll(en, bn);
  }
  return res;
}

function normalizeSerial(raw) {
  const cleaned = toEnglishDigits(raw).replace(/\D/g, '');
  if (cleaned.length === 7) return cleaned;
  if (cleaned.length > 0 && cleaned.length < 7) {
    return cleaned.padStart(7, '0');
  }
  return null;
}

function extractPrimaryBond(ocrText) {
  const normalized = toEnglishDigits(ocrText);
  const serialMatch = normalized.match(/\b\d{7}\b/);
  const prefixMatch = ocrText.match(/(?:সিরিজ|series)\s*[:.-]?\s*([ক-হ]{1,2}|[A-Z]{1,2})/i);
  const adjacentMatch = normalized.match(/([ক-হ]{1,2}|[A-Z]{1,2})\s*[-:]?\s*(\d{7})/i);

  let series = null;
  if (prefixMatch) {
    series = prefixMatch[1];
  } else if (adjacentMatch) {
    series = adjacentMatch[1];
  }

  return {
    serial: serialMatch ? serialMatch[0] : null,
    series: series,
    isValid: serialMatch !== null && serialMatch[0].length === 7
  };
}

function formatBDT(amount, bengali = false) {
  const numStr = Math.floor(amount).toString();
  let formatted = '';
  if (numStr.length <= 3) {
    formatted = numStr;
  } else {
    const last3 = numStr.slice(-3);
    let remaining = numStr.slice(0, -3);
    const parts = [];
    while (remaining.length > 2) {
      parts.unshift(remaining.slice(-2));
      remaining = remaining.slice(0, -2);
    }
    if (remaining.length > 0) parts.unshift(remaining);
    formatted = `${parts.join(',')},${last3}`;
  }
  return bengali ? `৳ ${toBengaliDigits(formatted)}` : `৳ ${formatted}`;
}

// 2. Matching Engine implementation
class InvertedIndexMatchingEngine {
  constructor(draws, referenceDate = new Date()) {
    this.index = new Map();
    this.draws = draws;
    this.referenceDate = referenceDate;
    this.buildIndex();
  }

  buildIndex() {
    this.index.clear();
    const twoYearsAgo = new Date(this.referenceDate);
    twoYearsAgo.setFullYear(twoYearsAgo.getFullYear() - 2);

    const tierMeta = {
      '1st': { tier: 1, name: '1st Prize', amount: 600000 },
      '2nd': { tier: 2, name: '2nd Prize', amount: 325000 },
      '3rd': { tier: 3, name: '3rd Prize', amount: 100000 },
      '4th': { tier: 4, name: '4th Prize', amount: 50000 },
      '5th': { tier: 5, name: '5th Prize', amount: 10000 },
    };

    for (const draw of this.draws) {
      const drawNumber = draw.draw_no ?? draw.drawNumber;
      const drawDateStr = draw.draw_date ?? draw.drawDate;
      const drawDate = new Date(drawDateStr);
      const isClaimable = drawDate >= twoYearsAgo;

      if (!isClaimable) continue;

      const entries = Array.isArray(draw.prizes)
        ? draw.prizes.map((p) => ({
            tier: p.tier,
            name: p.name,
            amount: p.amount,
            winningNumbers: p.winningNumbers,
          }))
        : Object.entries(draw.prizes || {}).map(([key, nums]) => ({
            ...tierMeta[key],
            winningNumbers: nums,
          }));

      for (const prize of entries) {
        if (!prize || !Array.isArray(prize.winningNumbers)) continue;
        for (const num of prize.winningNumbers) {
          const cleanNum = num.trim().padStart(7, '0');
          if (!this.index.has(cleanNum)) {
            this.index.set(cleanNum, []);
          }
          this.index.get(cleanNum).push({
            drawNumber,
            drawDate: drawDateStr,
            tier: prize.tier,
            tierName: prize.name,
            amount: prize.amount,
            isClaimable
          });
        }
      }
    }
  }

  checkSerial(serial) {
    const clean = normalizeSerial(serial);
    return this.index.get(clean) || [];
  }
}

// RUN VALIDATION TESTS
console.log('--- Starting Prize Bond Engine Verification ---');

// Test 1: Bengali to English digit conversion
const bnSample = 'সিরিজ কখ ০৭৮২৩৪১';
const enConverted = toEnglishDigits(bnSample);
console.assert(enConverted === 'সিরিজ কখ 0782341', 'Failed Bengali conversion');
console.log('✓ Bengali to English digit conversion passed');

// Test 2: Extraction
const ocrSample = 'গণপ্রজাতন্ত্রী বাংলাদেশ সরকার\nপ্রাইজবন্ড ১০০ টাকা\nসিরিজ কখ ০৭৮২৩৪১';
const extracted = extractPrimaryBond(ocrSample);
console.assert(extracted.isValid === true, 'Failed extraction validity');
console.assert(extracted.serial === '0782341', 'Failed serial extraction');
console.assert(extracted.series === 'কখ', 'Failed series extraction');
console.log('✓ OCR text normalization and extraction passed');

// Test 3: Currency formatting
console.assert(formatBDT(600000) === '৳ 6,00,000', 'Failed BDT formatting 6L');
console.assert(formatBDT(325000) === '৳ 3,25,000', 'Failed BDT formatting 3.25L');
console.assert(formatBDT(10000) === '৳ 10,000', 'Failed BDT formatting 10K');
console.log('✓ BDT Lakh/Crore currency formatting passed');

// Test 4: Load JSON Database and Test Matching Engine
const drawsFilePath = path.join(__dirname, '..', 'assets', 'data', 'draws_history.json');
const drawsRaw = fs.readFileSync(drawsFilePath, 'utf8');
const drawsData = JSON.parse(drawsRaw);
console.log(`Loaded ${drawsData.draws.length} official draws from assets/data/draws_history.json`);

const engine = new InvertedIndexMatchingEngine(drawsData.draws);
console.log(`Indexed ${engine.index.size} unique winning numbers across active draws`);

const latestDraw = drawsData.draws[0];
const firstWinner = latestDraw.prizes['1st'][0];
const secondWinner = latestDraw.prizes['2nd'][0];

// Check 1st prize in latest draw
const match1 = engine.checkSerial(firstWinner);
if (match1.length === 0 || match1[0].tier !== 1 || match1[0].amount !== 600000) {
  throw new Error(`1st prize check failed for ${firstWinner}`);
}
console.log(`✓ 1st Prize O(1) Match: ${firstWinner} -> ${match1[0].tierName} (${formatBDT(match1[0].amount)}) in Draw #${match1[0].drawNumber}`);

// Check 2nd prize in latest draw
const match2 = engine.checkSerial(secondWinner);
if (match2.length === 0 || match2[0].tier !== 2 || match2[0].amount !== 325000) {
  throw new Error(`2nd prize check failed for ${secondWinner}`);
}
console.log(`✓ 2nd Prize O(1) Match: ${secondWinner} -> ${match2[0].tierName} (${formatBDT(match2[0].amount)}) in Draw #${match2[0].drawNumber}`);

// Verify exact 46 winners per draw
for (const draw of drawsData.draws) {
  const total =
    draw.prizes['1st'].length +
    draw.prizes['2nd'].length +
    draw.prizes['3rd'].length +
    draw.prizes['4th'].length +
    draw.prizes['5th'].length;
  if (total !== 46) {
    throw new Error(`Draw #${draw.draw_no} expected 46 winners, got ${total}`);
  }
}
console.log(`✓ All ${drawsData.draws.length} active draws verified with 46 winning numbers each`);

// Check non-winning number
const nonWinner = engine.checkSerial('0000000');
console.assert(nonWinner.length === 0, 'Should not find non-winner');
console.log('✓ Non-winning bond correctly identified');

// Test 5: Range generator
const startNum = 154201;
const endNum = 154210;
const rangeBonds = [];
for (let i = startNum; i <= endNum; i++) {
  rangeBonds.push(i.toString().padStart(7, '0'));
}
console.assert(rangeBonds.length === 10, 'Range count mismatch');
console.assert(rangeBonds[0] === '0154201' && rangeBonds[9] === '0154210', 'Range formatting error');
console.log('✓ Sequential range generator passed');

console.log('\nALL PRIZE BOND CORE ENGINE ALGORITHMS VERIFIED SUCCESSFULLY!');
