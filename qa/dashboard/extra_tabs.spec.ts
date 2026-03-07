import { test, expect } from '@playwright/test';
import { registerUser, loginUser } from '../helpers/auth';

const timestamp = Date.now();
const testPassword = 'test_password_123';

// Single user for all tab tests
const email = `extra_tabs_${timestamp}@example.com`;
const phone = `+1555${String(timestamp).slice(-7)}`;

// Second user for privacy tests
const email2 = `extra_tabs2_${timestamp}@example.com`;
const phone2 = `+1555${String(timestamp + 1).slice(-7)}`;

test.beforeAll(async ({ browser }) => {
  const page = await browser.newPage();
  await registerUser(page, email, testPassword, phone);
  await page.close();

  const page2 = await browser.newPage();
  await registerUser(page2, email2, testPassword, phone2);
  await page2.close();
});

test.describe('Finance Tab', () => {
  test.beforeEach(async ({ page }) => {
    await loginUser(page, email, testPassword);
  });

  test('navigates to finance tab and shows empty state', async ({ page }) => {
    await page.locator('#nav-finance').click();
    await expect(page.locator('#finance-view')).toBeVisible();
    await expect(page.locator('#bills-section')).toContainText('No bills');
    await expect(page.locator('#subscriptions-section')).toContainText(
      'No subscriptions'
    );
  });

  test('displays bills and subscriptions sections', async ({ page }) => {
    await page.locator('#nav-finance').click();
    await expect(page.locator('#bills-section')).toBeVisible();
    await expect(page.locator('#subscriptions-section')).toBeVisible();
  });
});

test.describe('Social Tab', () => {
  test.beforeEach(async ({ page }) => {
    await loginUser(page, email, testPassword);
  });

  test('navigates to social tab and shows empty state', async ({ page }) => {
    await page.locator('#nav-social').click();
    await expect(page.locator('#social-view')).toBeVisible();
    await expect(page.locator('#contacts-section')).toContainText(
      'No contacts'
    );
    await expect(page.locator('#rsvps-section')).toContainText('No RSVPs');
  });

  test('displays contacts and RSVPs sections', async ({ page }) => {
    await page.locator('#nav-social').click();
    await expect(page.locator('#contacts-section')).toBeVisible();
    await expect(page.locator('#rsvps-section')).toBeVisible();
  });
});

test.describe('Habits Tab', () => {
  test.beforeEach(async ({ page }) => {
    await loginUser(page, email, testPassword);
  });

  test('navigates to habits tab and shows empty state', async ({ page }) => {
    await page.locator('#nav-habits').click();
    await expect(page.locator('#habits-view')).toBeVisible();
    await expect(page.locator('#habits-view')).toContainText('No habits');
  });

  test('displays habits header', async ({ page }) => {
    await page.locator('#nav-habits').click();
    await expect(page.locator('#habits-view')).toContainText(
      'Habits & Routines'
    );
  });
});

test.describe('Health Tab', () => {
  test.beforeEach(async ({ page }) => {
    await loginUser(page, email, testPassword);
  });

  test('navigates to health tab and shows empty state', async ({ page }) => {
    await page.locator('#nav-health').click();
    await expect(page.locator('#health-view')).toBeVisible();
    await expect(page.locator('#health-view')).toContainText(
      'No health records'
    );
  });
});

test.describe('Preferences Tab', () => {
  test.beforeEach(async ({ page }) => {
    await loginUser(page, email, testPassword);
  });

  test('navigates to preferences tab and shows empty state', async ({
    page,
  }) => {
    await page.locator('#nav-preferences').click();
    await expect(page.locator('#preferences-view')).toBeVisible();
    await expect(page.locator('#preferences-view')).toContainText(
      'No preferences'
    );
  });

  test('displays preferences header', async ({ page }) => {
    await page.locator('#nav-preferences').click();
    await expect(page.locator('#preferences-view')).toContainText(
      'Learned Preferences'
    );
  });
});

test.describe('Privacy - Habits are private', () => {
  test('User A habits tab does not show User B habits (empty for fresh user)', async ({
    browser,
  }) => {
    const page1 = await browser.newPage();
    await loginUser(page1, email, testPassword);
    await page1.goto('/dashboard?tab=habits');
    await expect(page1.locator('#habits-view')).toContainText('No habits');

    const page2 = await browser.newPage();
    await loginUser(page2, email2, testPassword);
    await page2.goto('/dashboard?tab=habits');
    await expect(page2.locator('#habits-view')).toContainText('No habits');

    await page1.close();
    await page2.close();
  });
});

test.describe('Finance Shared Visibility', () => {
  test('both users see finance tab with same empty state', async ({
    browser,
  }) => {
    const page1 = await browser.newPage();
    await loginUser(page1, email, testPassword);
    await page1.goto('/dashboard?tab=finance');
    await expect(page1.locator('#finance-view')).toBeVisible();

    const page2 = await browser.newPage();
    await loginUser(page2, email2, testPassword);
    await page2.goto('/dashboard?tab=finance');
    await expect(page2.locator('#finance-view')).toBeVisible();

    await page1.close();
    await page2.close();
  });
});

test.describe('Mobile Responsive - Extra Tabs', () => {
  test.beforeEach(async ({ page }) => {
    await loginUser(page, email, testPassword);
    await page.setViewportSize({ width: 375, height: 667 });
  });

  test('finance tab renders on mobile viewport', async ({ page }) => {
    await page.goto('/dashboard?tab=finance');
    await expect(page.locator('#finance-view')).toBeVisible();
  });

  test('social tab renders on mobile viewport', async ({ page }) => {
    await page.goto('/dashboard?tab=social');
    await expect(page.locator('#social-view')).toBeVisible();
  });

  test('habits tab renders on mobile viewport', async ({ page }) => {
    await page.goto('/dashboard?tab=habits');
    await expect(page.locator('#habits-view')).toBeVisible();
  });

  test('health tab renders on mobile viewport', async ({ page }) => {
    await page.goto('/dashboard?tab=health');
    await expect(page.locator('#health-view')).toBeVisible();
  });

  test('preferences tab renders on mobile viewport', async ({ page }) => {
    await page.goto('/dashboard?tab=preferences');
    await expect(page.locator('#preferences-view')).toBeVisible();
  });
});
