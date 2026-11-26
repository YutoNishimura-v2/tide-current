import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const fields = [
  ['name', 30],
  ['subtitle', 30],
  ['searchTerms', 100],
  ['description', 4000],
  ['whatsNew', 4000],
];

export function validateMetadata(metadata) {
  return fields.flatMap(([field, limit]) => {
    const value = metadata?.[field];
    if (typeof value !== 'string' || value.trim().length === 0) {
      return [`${field} は必須です`];
    }
    const length = Array.from(value).length;
    if (length > limit) return [`${field} が ${limit} 字を超えています（${length} 字）`];
    const bytes = Buffer.byteLength(value, 'utf8');
    if (field === 'searchTerms' && bytes > limit) {
      return [`${field} が ${limit} バイトを超えています（${bytes} バイト）`];
    }
    return [];
  });
}

export const metadataURL = new URL('../docs/app-store/metadata.ja.json', import.meta.url);

if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  try {
    const issues = validateMetadata(JSON.parse(readFileSync(metadataURL, 'utf8')));
    if (issues.length) {
      console.error(issues.join('\n'));
      process.exitCode = 1;
    } else {
      console.log('App Store掲載文の文字数を確認しました');
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
