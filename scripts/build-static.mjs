// Assembles the static site (public/ + shared/) into dist/ for hosts such as Netlify.
import { cpSync, rmSync, mkdirSync } from 'node:fs';
rmSync('dist', { recursive: true, force: true });
mkdirSync('dist', { recursive: true });
cpSync('public', 'dist', { recursive: true });
cpSync('shared', 'dist/shared', { recursive: true });
console.log('dist/ ready');
