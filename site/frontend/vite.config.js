import { resolve } from 'node:path'
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// Deux pages dans une même compilation :
//   /        site vitrine      (index.html)        → senici.smallapp.org
//   /admin/  backoffice        (admin/index.html)  → senici-back.smallapp.org
// En développement (npm run dev), l'API Python tourne via docker compose (port 8017).
export default defineConfig({
  plugins: [react()],
  build: {
    rollupOptions: {
      input: {
        site: resolve(__dirname, 'index.html'),
        admin: resolve(__dirname, 'admin/index.html'),
      },
    },
  },
  server: {
    proxy: {
      '/api': { target: 'https://127.0.0.1:8017', secure: false },
      '/download': { target: 'https://127.0.0.1:8015', secure: false },
    },
  },
})
