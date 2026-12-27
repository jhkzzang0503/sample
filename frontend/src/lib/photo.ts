// 사진 올리기 규칙 (#1118) — 서버(ImageRules)와 같은 한도. 서버가 다시 검사하니 여기는 빨리 알려 주기 위한 것.
export const PHOTO_MAX = 3;
export const PHOTO_BYTES = 5 * 1024 * 1024;
export const PHOTO_ACCEPT = 'image/jpeg,image/png,image/webp';
const OK_TYPES = ['image/jpeg', 'image/png', 'image/webp'];
const OK_EXT = /\.(jpe?g|png|webp)$/i;

/** 고른 파일이 규칙에 맞으면 빈 문자열, 아니면 안내 문구. */
export function checkPhotoFile(f: File): string {
  if (!OK_TYPES.includes(f.type) || !OK_EXT.test(f.name)) return 'jpg · png · webp 사진만 올릴 수 있어요';
  if (f.size > PHOTO_BYTES) return '사진은 한 장에 5MB까지 올릴 수 있어요';
  if (f.size === 0) return '비어 있는 파일이에요';
  return '';
}
