import { defineConfig } from '@playwright/test';
import path from 'path';

const projectRoot = path.resolve(__dirname, '..');

export default defineConfig({
  testDir: '.',
  timeout: 30000,
  retries: 0,
  use: {
    baseURL: 'http://localhost:4002',
    headless: true,
  },
  webServer: {
    command: 'MIX_ENV=dev PORT=4002 mix ecto.migrate && MIX_ENV=dev PORT=4002 mix phx.server',
    port: 4002,
    reuseExistingServer: !process.env.CI,
    timeout: 30000,
    cwd: projectRoot,
  },
});
