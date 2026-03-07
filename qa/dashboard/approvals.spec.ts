import { test, expect } from '@playwright/test';
import { registerUser, loginUser } from '../helpers/auth';

const timestamp = Date.now();
const testEmail = `approvals_${timestamp}@example.com`;
const testPassword = 'test_password_123';
const testPhone = `+1555${String(timestamp).slice(-7)}`;

test.describe('Approval Queue', () => {
  test.beforeAll(async ({ browser }) => {
    const page = await browser.newPage();
    await registerUser(page, testEmail, testPassword, testPhone);
    await page.close();
  });

  test.beforeEach(async ({ page }) => {
    await loginUser(page, testEmail, testPassword);
  });

  test('navigates to approvals tab', async ({ page }) => {
    await page.locator('#nav-approvals').click();
    await expect(page.locator('#approvals-view')).toBeVisible();
  });

  test('shows empty state when no pending approvals', async ({ page }) => {
    await page.locator('#nav-approvals').click();
    await expect(page.locator('#approvals-view')).toContainText(
      'No pending approvals'
    );
  });
});
