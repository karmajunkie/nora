import { test, expect } from '@playwright/test';
import { registerUser, loginUser } from '../helpers/auth';

const timestamp = Date.now();
const testEmail = `history_${timestamp}@example.com`;
const testPassword = 'test_password_123';
const testPhone = `+1555${String(timestamp).slice(-7)}`;

test.describe('History View', () => {
  test.beforeAll(async ({ browser }) => {
    const page = await browser.newPage();
    await registerUser(page, testEmail, testPassword, testPhone);
    await page.close();
  });

  test.beforeEach(async ({ page }) => {
    await loginUser(page, testEmail, testPassword);
  });

  test('navigates to history tab', async ({ page }) => {
    await page.locator('#nav-history').click();
    await expect(page.locator('#history-view')).toBeVisible();
  });

  test('shows filter dropdowns', async ({ page }) => {
    await page.locator('#nav-history').click();
    await expect(page.locator('#history-filter-form')).toBeVisible();
    await expect(
      page.locator('#history-filter-form select[name="filter[agent]"]')
    ).toBeVisible();
    await expect(
      page.locator('#history-filter-form select[name="filter[status]"]')
    ).toBeVisible();
  });

  test('shows empty state when no history', async ({ page }) => {
    await page.locator('#nav-history').click();
    await expect(page.locator('#history-view')).toContainText(
      'No history entries'
    );
  });
});
