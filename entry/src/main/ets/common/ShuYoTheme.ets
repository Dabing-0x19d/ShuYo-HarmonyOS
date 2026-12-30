export interface ShuYoPalette {
  id: string;
  name: ResourceStr;
  accentHex: string;
  accentSoftLight: string;
  accentSoftDark: string;
  skyTopLight: string;
  skyBottomLight: string;
  skyTopDark: string;
  skyBottomDark: string;
}

export const SHUYO_PALETTES: Array<ShuYoPalette> = [
  {
    id: 'shu_blue',
    name: $r('app.string.palette_shu_blue'),
    accentHex: '#1668DC',
    accentSoftLight: '#E8F1FF',
    accentSoftDark: '#172947',
    skyTopLight: '#C9E1FF',
    skyBottomLight: '#F3F6FB',
    skyTopDark: '#0D1F3D',
    skyBottomDark: '#0B0F17'
  },
  {
    id: 'panhe_teal',
    name: $r('app.string.palette_panhe_teal'),
    accentHex: '#0D9488',
    accentSoftLight: '#E6F7F5',
    accentSoftDark: '#123332',
    skyTopLight: '#C8EFEA',
    skyBottomLight: '#F2F8F7',
    skyTopDark: '#0B2B2B',
    skyBottomDark: '#0A1012'
  },
  {
    id: 'crimson_maple',
    name: $r('app.string.palette_crimson_maple'),
    accentHex: '#C2415C',
    accentSoftLight: '#FDECF0',
    accentSoftDark: '#3E1A24',
    skyTopLight: '#FADAE2',
    skyBottomLight: '#FAF5F6',
    skyTopDark: '#33121E',
    skyBottomDark: '#120C0F'
  },
  {
    id: 'starry_indigo',
    name: $r('app.string.palette_starry_indigo'),
    accentHex: '#4F46E5',
    accentSoftLight: '#EEF0FF',
    accentSoftDark: '#201F4A',
    skyTopLight: '#D8DCFF',
    skyBottomLight: '#F5F6FC',
    skyTopDark: '#17163B',
    skyBottomDark: '#0B0C16'
  }
];

export const CARD_SHADOW: ShadowOptions = {
  radius: 18,
  color: $r('app.color.card_shadow'),
  offsetX: 0,
  offsetY: 6
};

export const COURSE_BLOCK_COLORS: Array<string> = [
  '#1668DC',
  '#0D9488',
  '#7C3AED',
  '#D97706',
  '#DB2777',
  '#2563EB',
  '#059669',
  '#EA580C'
];

export function resolvePalette(id: string): ShuYoPalette {
  for (let i = 0; i < SHUYO_PALETTES.length; i++) {
    if (SHUYO_PALETTES[i].id === id) {
      return SHUYO_PALETTES[i];
    }
  }
  return SHUYO_PALETTES[0];
}

export function courseAccentColor(courseCode: string, seed: number = 0): string {
  let hash: number = seed * 131;
  for (let i = 0; i < courseCode.length; i++) {
    hash = (hash * 31 + courseCode.charCodeAt(i)) % 10000;
  }
  return COURSE_BLOCK_COLORS[Math.abs(hash) % COURSE_BLOCK_COLORS.length];
}
