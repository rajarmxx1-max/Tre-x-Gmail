import { AppError } from './rpc';

const MAX_CHARS = 200000; // batas set_my_photo (char_length <= 200000)

function loadImage(file: File): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const url = URL.createObjectURL(file);
    const img = new Image();
    img.onload = () => {
      URL.revokeObjectURL(url);
      resolve(img);
    };
    img.onerror = () => {
      URL.revokeObjectURL(url);
      reject(new AppError('Gambar tidak bisa dibaca. Pilih file lain.'));
    };
    img.src = url;
  });
}

/** Ubah foto jadi JPEG kecil (maks 256 px) yang muat di batas set_my_photo. */
export async function compressAvatar(file: File): Promise<string> {
  if (!file.type.startsWith('image/')) throw new AppError('File harus berupa gambar.');
  const img = await loadImage(file);
  const scale = Math.min(1, 256 / Math.max(img.width, img.height));
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(img.width * scale));
  canvas.height = Math.max(1, Math.round(img.height * scale));
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new AppError('Browser tidak mendukung pengolahan gambar.');
  ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
  for (const q of [0.9, 0.8, 0.7, 0.6, 0.5]) {
    const url = canvas.toDataURL('image/jpeg', q);
    if (url.length <= MAX_CHARS) return url;
  }
  throw new AppError('Foto terlalu besar. Pilih foto yang lebih sederhana.');
}
