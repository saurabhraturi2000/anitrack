import path from 'node:path';
import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, '.', '');
  const basePath = env.VITE_BASE_PATH?.trim();
  const normalizedBasePath = basePath
    ? `/${basePath.replace(/^\/+|\/+$/g, '')}/`
    : '/';

  return {
    base: normalizedBasePath,
    server: {
      port: 3000,
      host: '0.0.0.0',
      proxy: {
        '/api/anilist': {
          target: 'https://graphql.anilist.co',
          changeOrigin: true,
          secure: true,
          rewrite: () => '/',
        },
      },
    },
    plugins: [tailwindcss(), react()],
    resolve: {
      alias: {
        '@': path.resolve(import.meta.dirname, 'src'),
      },
    },
    build: {
      target: 'es2022',
      cssMinify: true,
      sourcemap: false,
      rolldownOptions: {
        output: {
          codeSplitting: {
            groups: [
              {
                name: 'vendor-react',
                test: /node_modules[\\/](react|react-dom|react-router|react-router-dom|scheduler)[\\/]/,
              },
              {
                name: 'vendor-icons',
                test: /node_modules[\\/]lucide-react[\\/]/,
              },
            ],
          },
        },
      },
    },
  };
});
