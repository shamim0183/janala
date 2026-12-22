/// <reference types="vite/client" />
import { describe, expect, it } from 'vitest';
import { cleanLiveCategory, isBanglaChannel } from '../../../apps/web/src/features/live_tv/domain/broadcasterRules';

// same cases as Janala Next (live_category_test.dart)
describe('Bangla channels first', () => {
  it.each([
    ['Bangla', 'RTV (Austria) (1080p)', 'Other', false],
    ['Bangla', 'NTV (Turkiye)', 'Other', false],
    ['Bangla', 'ATN Bangla UK', 'Bangla', true],
    ['News', 'Somoy TV (1080p)', 'News', true],
    ['News', 'Jamuna TV', 'News', true],
    ['News', 'NTV (1080p)', 'News', false],
    ['Entertainment', 'NTV HD', 'Entertainment', true],
    ['News', 'BBC News (1080p)', 'News', false],
    ['Sports', 'T Sports HD', 'Sports', true],
    ['Bangla', 'RTV (720p)', 'Bangla', true],
  ])('%s / %s', (cat, name, clean, bangla) => {
    expect(cleanLiveCategory(cat, name)).toBe(clean);
    expect(isBanglaChannel(cat, name)).toBe(bangla);
  });
});
