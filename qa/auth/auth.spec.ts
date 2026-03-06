import { test, expect } from '@playwright/test';
import { registerUser, loginUser } from '../helpers/auth';

const timestamp = Date.now();
const testEmail = `e2e_${timestamp}@example.com`;
const testPassword = 'test_password_123';
const testPhone = `+1555${String(timestamp).slice(-7)}`;

test.describe('Registration', () => {
  test('registration flow creates a new user and lands on dashboard', async ({
    page,
  }) => {
    await registerUser(page, testEmail, testPassword, testPhone);
    await expect(page).toHaveURL('/dashboard');
    await expect(page.locator('body')).toContainText('Dashboard');
  });
});

test.describe('Login', () => {
  const loginEmail = `login_${timestamp}@example.com`;
  const loginPhone = `+1555${String(timestamp + 1).slice(-7)}`;

  test.beforeAll(async ({ browser }) => {
    const page = await browser.newPage();
    await registerUser(page, loginEmail, testPassword, loginPhone);
    await page.close();
  });

  test('login with valid credentials reaches dashboard', async ({ page }) => {
    await loginUser(page, loginEmail, testPassword);
    await expect(page).toHaveURL('/dashboard');
    await expect(page.locator('body')).toContainText('Dashboard');
    await expect(page.locator('body')).toContainText(loginEmail);
  });

  test('login with invalid credentials shows error', async ({ page }) => {
    await page.goto('/users/log-in');
    const form = page.locator('#login_form_password');
    await form.locator('[name="user[email]"]').fill(loginEmail);
    await form.locator('[name="user[password]"]').fill('wrong_password_!');
    await form.getByRole('button', { name: /Log in/ }).first().click();
    await expect(page.locator('body')).toContainText(
      'Invalid email or password'
    );
  });

  test('logout returns to home page', async ({ page }) => {
    await loginUser(page, loginEmail, testPassword);
    await expect(page).toHaveURL('/dashboard');
    // The logout link uses data-method="delete" which requires Phoenix JS.
    // Submit the DELETE request directly via a hidden form.
    await page.evaluate(() => {
      const link = document.querySelector(
        'a[href="/users/log-out"][data-method="delete"]'
      ) as HTMLAnchorElement;
      const csrf = link.getAttribute('data-csrf')!;
      const form = document.createElement('form');
      form.method = 'POST';
      form.action = '/users/log-out';
      const methodInput = document.createElement('input');
      methodInput.type = 'hidden';
      methodInput.name = '_method';
      methodInput.value = 'delete';
      const csrfInput = document.createElement('input');
      csrfInput.type = 'hidden';
      csrfInput.name = '_csrf_token';
      csrfInput.value = csrf;
      form.appendChild(methodInput);
      form.appendChild(csrfInput);
      document.body.appendChild(form);
      form.submit();
    });
    await page.waitForURL('/');
    await expect(page.locator('body')).toContainText('Log in');
  });

  test('unauthenticated visit to /dashboard redirects to login', async ({
    page,
  }) => {
    await page.goto('/dashboard');
    await expect(page).toHaveURL(/\/users\/log-in/);
  });
});
