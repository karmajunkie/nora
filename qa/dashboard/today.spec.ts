import { test, expect } from '@playwright/test';
import { registerUser, loginUser } from '../helpers/auth';

const timestamp = Date.now();
const testEmail = `today_${timestamp}@example.com`;
const testPassword = 'test_password_123';
const testPhone = `+1555${String(timestamp).slice(-7)}`;

test.describe('Today View', () => {
  test.beforeAll(async ({ browser }) => {
    const page = await browser.newPage();
    await registerUser(page, testEmail, testPassword, testPhone);
    await page.close();
  });

  test.beforeEach(async ({ page }) => {
    await loginUser(page, testEmail, testPassword);
  });

  test('renders today view by default', async ({ page }) => {
    await expect(page.locator('#today-view')).toBeVisible();
    await expect(page.locator('#today-events')).toBeVisible();
    await expect(page.locator('#today-tasks')).toBeVisible();
    await expect(page.locator('#today-family')).toBeVisible();
  });

  test('shows end-of-day recap section', async ({ page }) => {
    await expect(page.locator('#end-of-day-recap')).toBeVisible();
    await expect(page.locator('#end-of-day-recap')).toContainText(
      'Tomorrow Preview'
    );
  });

  test('shows empty states when no data', async ({ page }) => {
    await expect(page.locator('#today-events')).toContainText(
      'No events scheduled'
    );
    await expect(page.locator('#today-tasks')).toContainText(
      'No urgent tasks'
    );
    await expect(page.locator('#today-family')).toContainText(
      'No family activities'
    );
  });
});
