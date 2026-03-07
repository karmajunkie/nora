import { test, expect } from '@playwright/test';
import { registerUser, loginUser } from '../helpers/auth';

const timestamp = Date.now();
const testEmail = `home_${timestamp}@example.com`;
const testPassword = 'test_password_123';
const testPhone = `+1555${String(timestamp).slice(-7)}`;

test.describe('Home Display', () => {
  test.beforeAll(async ({ browser }) => {
    const page = await browser.newPage();
    await registerUser(page, testEmail, testPassword, testPhone);
    await page.close();
  });

  test('loads at /dashboard/home without authentication', async ({
    browser,
  }) => {
    const context = await browser.newContext();
    const page = await context.newPage();
    await page.goto('/dashboard/home');
    // Should NOT redirect to login
    await expect(page).toHaveURL(/\/dashboard\/home/);
    await expect(page.locator('#home-display')).toBeVisible();
    await expect(page.locator('body')).toContainText('Home Display');
    await context.close();
  });

  test('all six sections render', async ({ browser }) => {
    const context = await browser.newContext();
    const page = await context.newPage();
    await page.goto('/dashboard/home');

    await expect(page.locator('#schedule-section')).toBeVisible();
    await expect(page.locator('#weather-section')).toBeVisible();
    await expect(page.locator('#dinner-section')).toBeVisible();
    await expect(page.locator('#tasks-section')).toBeVisible();
    await expect(page.locator('#countdowns-section')).toBeVisible();
    await expect(page.locator('#messages-section')).toBeVisible();

    await context.close();
  });

  test('no private data appears on home display', async ({ browser }) => {
    const context = await browser.newContext();
    const page = await context.newPage();
    await page.goto('/dashboard/home');

    // The home display should not contain any indicators of private data
    // All sections should only show shared data or empty states
    const content = await page.locator('#home-display').textContent();
    expect(content).not.toContain('private');
    expect(content).not.toContain('Private');

    await context.close();
  });

  test('message posted from main dashboard appears on home display', async ({
    browser,
  }) => {
    // Open home display in a fresh context (no auth)
    const homeContext = await browser.newContext();
    const homePage = await homeContext.newPage();
    await homePage.goto('/dashboard/home');
    await expect(homePage.locator('#messages-section')).toBeVisible();

    // Log in on main dashboard and post a message
    const dashContext = await browser.newContext();
    const dashPage = await dashContext.newPage();
    await loginUser(dashPage, testEmail, testPassword);

    // Wait for LiveView to connect
    await dashPage.waitForSelector('[data-phx-main]', { timeout: 5000 });
    await dashPage.waitForTimeout(500);

    // Navigate to today tab (default)
    await expect(dashPage.locator('#home-message-board')).toBeVisible();

    // Fill and submit the message form
    const messageText = `Test message ${Date.now()}`;
    await dashPage.locator('#home-message-form').locator('input[type="text"]').fill(messageText);
    await dashPage.locator('#home-message-form button[type="submit"]').click();

    // Verify message appears on main dashboard
    await expect(dashPage.locator('#home-message-board')).toContainText(
      messageText,
      { timeout: 10000 }
    );

    // Verify message appears on home display via PubSub
    await expect(homePage.locator('#messages-section')).toContainText(
      messageText,
      { timeout: 5000 }
    );

    await homeContext.close();
    await dashContext.close();
  });

  test('night mode activates', async ({ browser }) => {
    const context = await browser.newContext();
    const page = await context.newPage();
    await page.goto('/dashboard/home');

    // Wait for LiveView to connect
    await page.waitForSelector('[data-phx-main]', { timeout: 5000 });
    await page.waitForTimeout(500);

    // Night mode toggle should be visible
    await expect(page.locator('#night-mode-toggle')).toBeVisible();

    // Click night mode toggle
    await page.locator('#night-mode-toggle').click();

    // In night mode, the display should have the night mode class (bg-black)
    await expect(page.locator('#home-display')).toHaveClass(/bg-black/);

    // Toggle back
    await page.locator('#night-mode-toggle').click();
    await expect(page.locator('#home-display')).not.toHaveClass(/bg-black/);

    await context.close();
  });
});
