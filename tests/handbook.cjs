// Run with Node and locally installed Playwright browsers. No network needed.
const assert = require('node:assert/strict');
const {pathToFileURL} = require('node:url');
const path = require('node:path');
const playwright = require('playwright');
(async () => {
  for (const engine of ['chromium','firefox','webkit']) {
    const browser = await playwright[engine].launch();
    try {
      const page = await browser.newPage({offline:true, viewport:{width:1280,height:800}});
      page.setDefaultTimeout(4000);
      const errors = [];
      page.on('pageerror', e => errors.push(e.message));
      page.on('request', req => { if (!req.url().startsWith('file:')) errors.push(req.url()); });
      await page.goto(pathToFileURL(path.resolve(__dirname,'../Rust_Server_Administrator_Handbook.html')).href);
      assert(await page.evaluate(() => {
        const ids = [...document.querySelectorAll('[id]')].map(node => node.id);
        return new Set(ids).size === ids.length && [...document.links].every(a =>
          !a.hash || document.getElementById(a.hash.slice(1)));
      }));
      assert.equal(await page.locator('nav a').count(), 17);
      await page.locator('summary').first().focus();
      await page.keyboard.press('Enter');
      assert.equal(await page.locator('details').first().getAttribute('open'), null);
      await page.fill('#search','biweekly');
      assert.equal(await page.locator('nav a:visible').count(),1);
      await page.click('nav a[href="#calendar"]');
      await page.waitForSelector('nav a[href="#calendar"][aria-current]');
      await page.fill('#search','');
      await page.click('#theme');
      assert(await page.locator('html.dark').count());
      await page.locator('pre button').first().click();
      await page.waitForFunction(() => /Copied|Selected/.test(document.querySelector('pre button').textContent));
      await page.setViewportSize({width:360,height:740});
      await page.waitForSelector('#contents',{state:'hidden'});
      await page.click('#toggle');
      await page.click('nav a[href="#scripts"]');
      await page.waitForSelector('#contents',{state:'hidden'});
      assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
      await page.emulateMedia({media:'print'});
      assert(!(await page.locator('#toggle').isVisible()));
      assert.deepEqual(errors, []);
      console.log(engine, 'offline handbook checks passed');
    } finally { await browser.close(); }
  }
})().catch(error => {console.error(error);process.exitCode=1;});
