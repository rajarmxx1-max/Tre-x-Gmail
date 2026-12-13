export const isValidEmail = (v: string) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v.trim());
export const isValidUsername = (v: string) => /^[a-zA-Z0-9_]{3,24}$/.test(v.trim());
// Nomor Dana: diawali 08, total 10-13 digit (spasi dan strip diabaikan).
export const isValidDana = (v: string) => /^08\d{8,11}$/.test(v.replace(/[\s-]/g, ''));
