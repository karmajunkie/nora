import { test, expect } from '@playwright/test';
import { registerUser } from '../helpers/auth';

const timestamp = Date.now();
const testEmail = `dash_${timestamp}@example.com`;
const testPassword = 'test_password_123';
const testPhone = `+1555${String(timestamp).slice(-7)}`;

test.describe('Dashboard', () => {
  test.beforeAll(async ({ browser }) => {
    const page = await browser.newPage();
    await registerUser(page, testEmail, testPassword, testPhone);
    await page.close();
  });

  test.beforeEach(async ({ page }) => {
    // Log in before each test
    await page.goto('/users/log-in');
    const form = page.locator('#login_form_password');
    await form.locator('[name="user[email]"]').fill(testEmail);
    await form.locator('[name="user[password]"]').fill(testPassword);
    await form.getByRole('button', { name: /Log in/ }).first().click();
    await page.waitForURL('/dashboard');
  });

  test('authenticated user sees dashboard with assistant name', async ({
    page,
  }) => {
    await expect(page.locator('body')).toContainText('Nora');
    await expect(page.locator('#message-input')).toBeVisible();
    await expect(page.locator('#message-form')).toBeVisible();
  });

  test('unauthenticated access redirects to login', async ({ browser }) => {
    const context = await browser.newContext();
    const page = await context.newPage();
    await page.goto('/dashboard');
    await expect(page).toHaveURL(/\/users\/log-in/);
    await context.close();
  });

  test('navigation shell has links for all planned sections', async ({
    page,
  }) => {
    await expect(page.locator('#nav-today')).toBeVisible();
    await expect(page.locator('#nav-meals')).toBeVisible();
    await expect(page.locator('#nav-family')).toBeVisible();
    await expect(page.locator('#nav-approvals')).toBeVisible();
    await expect(page.locator('#nav-history')).toBeVisible();
    await expect(page.locator('#nav-preferences')).toBeVisible();
  });

  test('typing a message and submitting shows response without page reload', async ({
    page,
  }) => {
    // Wait for LiveView to be connected
    await page.waitForSelector('[data-phx-main]', { timeout: 5000 });
    await page.waitForTimeout(500);

    const input = page.locator('#message-input');
    await input.fill('Hello Nora');
    await input.press('Enter');

    // Wait for the response to appear (the mock LLM returns a response)
    await expect(page.locator('#conversations')).toContainText('Hello Nora', {
      timeout: 10000,
    });
    await expect(page.locator('#conversations')).toContainText(
      "I'm here to help"
    );
  });

  test('dashboard is usable on mobile viewport (375px width)', async ({
    browser,
  }) => {
    const context = await browser.newContext({
      viewport: { width: 375, height: 667 },
    });
    const page = await context.newPage();

    // Log in
    await page.goto('/users/log-in');
    const form = page.locator('#login_form_password');
    await form.locator('[name="user[email]"]').fill(testEmail);
    await form.locator('[name="user[password]"]').fill(testPassword);
    await form.getByRole('button', { name: /Log in/ }).first().click();
    await page.waitForURL('/dashboard');

    // Dashboard should be visible and usable
    await expect(page.locator('#message-input')).toBeVisible();
    await expect(page.locator('#message-form')).toBeVisible();

    // Navigation should be visible (icons may be shown without labels)
    await expect(page.locator('#nav-today')).toBeVisible();

    await context.close();
  });
});
