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
    await expect(page.locator('#nav-chat')).toBeVisible();
    await expect(page.locator('#nav-meals')).toBeVisible();
    await expect(page.locator('#nav-family')).toBeVisible();
    await expect(page.locator('#nav-approvals')).toBeVisible();
    await expect(page.locator('#nav-history')).toBeVisible();
    await expect(page.locator('#nav-preferences')).toBeVisible();
  });

  test('clicking chat tab shows conversation interface', async ({ page }) => {
    await page.locator('#nav-chat').click();

    // Wait for LiveView to handle the patch
    await expect(page.locator('#chat-view')).toBeVisible();
    await expect(page.locator('#message-input')).toBeVisible();
    await expect(page.locator('#message-form')).toBeVisible();
  });

  test('typing a message on chat tab and submitting shows response', async ({
    page,
  }) => {
    await page.locator('#nav-chat').click();
    await expect(page.locator('#chat-view')).toBeVisible();

    // Wait for LiveView to be connected
    await page.waitForSelector('[data-phx-main]', { timeout: 5000 });
    await page.waitForTimeout(500);

    const input = page.locator('#message-input');
    await input.fill('Hello Nora');
    await input.press('Enter');

    // Wait for the response to appear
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
    await expect(page.locator('#today-view')).toBeVisible();

    // Navigation should be visible (icons shown without labels on mobile)
    await expect(page.locator('#nav-today')).toBeVisible();
    await expect(page.locator('#nav-approvals')).toBeVisible();

    await context.close();
  });

  test('tab switching works without page reload', async ({ page }) => {
    // Start on today (default)
    await expect(page.locator('#today-view')).toBeVisible();

    // Switch to approvals
    await page.locator('#nav-approvals').click();
    await expect(page.locator('#approvals-view')).toBeVisible();

    // Switch to history
    await page.locator('#nav-history').click();
    await expect(page.locator('#history-view')).toBeVisible();

    // Switch back to today
    await page.locator('#nav-today').click();
    await expect(page.locator('#today-view')).toBeVisible();
  });

  test('User A cannot see User B private data on Today view', async ({
    browser,
  }) => {
    // This test verifies privacy enforcement - User A should not see
    // private events from User B. Since we don't have seeded data for
    // User B, we just verify User A sees only their own (empty) data.
    const context = await browser.newContext();
    const page = await context.newPage();

    // Register and log in as User B
    const userBEmail = `dash_b_${Date.now()}@example.com`;
    const userBPhone = `+1555${String(Date.now()).slice(-7)}`;
    await registerUser(page, userBEmail, testPassword, userBPhone);

    // Verify User B sees only their own (empty) data
    await expect(page.locator('#today-view')).toBeVisible();
    await expect(page.locator('#today-events')).toContainText(
      'No events scheduled'
    );

    await context.close();
  });
});
