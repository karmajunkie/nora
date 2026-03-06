import { Page } from '@playwright/test';

export async function registerUser(
  page: Page,
  email: string,
  password: string,
  phone: string
) {
  await page.goto('/users/register');
  await page.fill('[name="user[email]"]', email);
  await page.fill('[name="user[password]"]', password);
  await page.fill('[name="user[phone_number]"]', phone);
  await page.getByRole('button', { name: 'Create an account' }).click();
  await page.waitForURL('/dashboard');
}

export async function loginUser(page: Page, email: string, password: string) {
  await page.goto('/users/log-in');
  const form = page.locator('#login_form_password');
  await form.locator('[name="user[email]"]').fill(email);
  await form.locator('[name="user[password]"]').fill(password);
  await form.getByRole('button', { name: /Log in/ }).first().click();
  await page.waitForURL('/dashboard');
}
