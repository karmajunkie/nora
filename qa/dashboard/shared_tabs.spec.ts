import { test, expect } from '@playwright/test';
import { registerUser, loginUser } from '../helpers/auth';

const timestamp = Date.now();
const testPassword = 'test_password_123';

test.describe('Meals Tab', () => {
  const email = `meals_tab_${timestamp}@example.com`;
  const phone = `+1555${String(timestamp).slice(-7)}`;

  test.beforeAll(async ({ browser }) => {
    const page = await browser.newPage();
    await registerUser(page, email, testPassword, phone);
    await page.close();
  });

  test.beforeEach(async ({ page }) => {
    await loginUser(page, email, testPassword);
  });

  test('navigates to meals tab and shows empty state', async ({ page }) => {
    await page.locator('#nav-meals').click();
    await expect(page.locator('#meals-view')).toBeVisible();
    await expect(page.locator('#meal-plan')).toContainText('No meals planned');
    await expect(page.locator('#grocery-list')).toContainText(
      'No grocery items'
    );
  });

  test('displays weekly meal plan and grocery list sections', async ({
    page,
  }) => {
    await page.locator('#nav-meals').click();
    await expect(page.locator('#meals-view')).toBeVisible();
    await expect(page.locator('#meal-plan')).toBeVisible();
    await expect(page.locator('#grocery-list')).toBeVisible();
  });
});

test.describe('Family Tab', () => {
  const email = `family_tab_${timestamp}@example.com`;
  const phone = `+1555${String(timestamp + 2).slice(-7)}`;

  test.beforeAll(async ({ browser }) => {
    const page = await browser.newPage();
    await registerUser(page, email, testPassword, phone);
    await page.close();
  });

  test.beforeEach(async ({ page }) => {
    await loginUser(page, email, testPassword);
  });

  test('navigates to family tab and shows empty state', async ({ page }) => {
    await page.locator('#nav-family').click();
    await expect(page.locator('#family-view')).toBeVisible();
    await expect(page.locator('#family-view')).toContainText(
      'No family members'
    );
  });

  test('displays family board header', async ({ page }) => {
    await page.locator('#nav-family').click();
    await expect(page.locator('#family-view')).toContainText('Family Board');
  });
});

test.describe('LifeAdmin Tab', () => {
  const email = `lifeadmin_tab_${timestamp}@example.com`;
  const phone = `+1555${String(timestamp + 3).slice(-7)}`;

  test.beforeAll(async ({ browser }) => {
    const page = await browser.newPage();
    await registerUser(page, email, testPassword, phone);
    await page.close();
  });

  test.beforeEach(async ({ page }) => {
    await loginUser(page, email, testPassword);
  });

  test('navigates to life_admin tab and shows empty state', async ({
    page,
  }) => {
    await page.goto('/dashboard?tab=life_admin');
    await expect(page.locator('#life-admin-view')).toBeVisible();
    await expect(page.locator('#life-admin-view')).toContainText(
      'No upcoming obligations'
    );
  });

  test('displays LifeAdmin radar header', async ({ page }) => {
    await page.goto('/dashboard?tab=life_admin');
    await expect(page.locator('#life-admin-view')).toContainText(
      'LifeAdmin Radar'
    );
  });
});

test.describe('Shared Data Visibility', () => {
  const email1 = `shared_vis1_${timestamp}@example.com`;
  const phone1 = `+1555${String(timestamp + 4).slice(-7)}`;
  const email2 = `shared_vis2_${timestamp}@example.com`;
  const phone2 = `+1555${String(timestamp + 5).slice(-7)}`;

  test.beforeAll(async ({ browser }) => {
    const page1 = await browser.newPage();
    await registerUser(page1, email1, testPassword, phone1);
    await page1.close();

    const page2 = await browser.newPage();
    await registerUser(page2, email2, testPassword, phone2);
    await page2.close();
  });

  test('both users see the same navigation tabs', async ({ browser }) => {
    const page1 = await browser.newPage();
    await loginUser(page1, email1, testPassword);
    await expect(page1.locator('#nav-meals')).toBeVisible();
    await expect(page1.locator('#nav-family')).toBeVisible();

    const page2 = await browser.newPage();
    await loginUser(page2, email2, testPassword);
    await expect(page2.locator('#nav-meals')).toBeVisible();
    await expect(page2.locator('#nav-family')).toBeVisible();

    await page1.close();
    await page2.close();
  });
});

test.describe('Mobile Responsive - Shared Tabs', () => {
  const email = `mobile_shared_${timestamp}@example.com`;
  const phone = `+1555${String(timestamp + 6).slice(-7)}`;

  test.beforeAll(async ({ browser }) => {
    const page = await browser.newPage();
    await registerUser(page, email, testPassword, phone);
    await page.close();
  });

  test.beforeEach(async ({ page }) => {
    await loginUser(page, email, testPassword);
    await page.setViewportSize({ width: 375, height: 667 });
  });

  test('meals tab renders on mobile viewport', async ({ page }) => {
    await page.goto('/dashboard?tab=meals');
    await expect(page.locator('#meals-view')).toBeVisible();
  });

  test('family tab renders on mobile viewport', async ({ page }) => {
    await page.goto('/dashboard?tab=family');
    await expect(page.locator('#family-view')).toBeVisible();
  });

  test('life admin tab renders on mobile viewport', async ({ page }) => {
    await page.goto('/dashboard?tab=life_admin');
    await expect(page.locator('#life-admin-view')).toBeVisible();
  });
});
