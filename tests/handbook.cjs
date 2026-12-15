// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2023-2026 WildCat Studio
// Run with Node and locally installed Playwright browsers. No network needed.
const assert = require('node:assert/strict');
const {pathToFileURL} = require('node:url');
const path = require('node:path');
const fs = require('node:fs');
const os = require('node:os');
const playwright = require('playwright');
const root = path.resolve(__dirname,'..');
const book = path.join(root,'Rust_Server_Administrator_Handbook.html');
(async () => {
  for (const engine of ['chromium','firefox','webkit']) {
    const browser = await playwright[engine].launch();
    try {
      const page = await browser.newPage({offline:true, viewport:{width:1280,height:800}});
      page.setDefaultTimeout(4000);
      const errors = [];
      page.on('pageerror', e => errors.push(e.message));
      page.on('request', req => { if (!req.url().startsWith('file:')) errors.push(req.url()); });
      await page.goto(pathToFileURL(book).href);
      assert.equal(await page.locator('h1').count(), 1);
      // Every screenshot is described, sized, deferred, present beside the file and loadable.
      const images = await page.evaluate(() => [...document.images].map(img => ({src: img.getAttribute('src'),
        alt: img.alt.trim(), width: Number(img.getAttribute('width')), height: Number(img.getAttribute('height')),
        loading: img.getAttribute('loading')})));
      assert(images.length, 'no screenshots');
      for (const img of images) {
        assert(/^img\/(windows|ubuntu)-[a-z-]+\.webp$/.test(img.src), img.src);
        assert(img.alt && img.width > 0 && img.height > 0 && img.loading === 'lazy', img.src);
      }
      const absent = images.filter(img => !fs.existsSync(path.join(root,img.src))).map(img => img.src);
      assert.deepEqual(absent, [], 'missing screenshots');
      const sizes = await page.evaluate(() => Promise.all([...document.images].map(async img => {
        const copy = new Image();
        copy.src = img.getAttribute('src');
        await copy.decode();
        return `${img.getAttribute('src')} ${copy.naturalWidth}x${copy.naturalHeight}`;
      })));
      assert.deepEqual(sizes, images.map(img => `${img.src} ${img.width}x${img.height}`));
      assert(await page.evaluate(() => {
        const ids = [...document.querySelectorAll('[id]')].map(node => node.id);
        return new Set(ids).size === ids.length && [...document.links].every(a =>
          !a.hash || document.getElementById(a.hash.slice(1)));
      }));
      assert.equal(await page.locator('nav a').count(), 33);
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
      await page.evaluate(() => Promise.all([...document.images].map(img => { img.loading = 'eager'; return img.decode(); })));
      assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth &&
        [...document.images].every(img => img.getBoundingClientRect().right <= innerWidth)), 'narrow overflow');
      await page.emulateMedia({media:'print'});
      assert(!(await page.locator('#toggle').isVisible()));
      assert.deepEqual(errors, []);
      // The copy kept with an installed server has no img folder: it says so instead of showing broken pictures.
      const alone = fs.mkdtempSync(path.join(os.tmpdir(),'handbook-'));
      try {
        fs.copyFileSync(book, path.join(alone,path.basename(book)));
        await page.goto(pathToFileURL(path.join(alone,path.basename(book))).href);
        await page.evaluate(() => document.querySelectorAll('img').forEach(img => { img.loading = 'eager'; }));
        await page.waitForFunction(() => document.querySelectorAll('figure.missing').length === document.images.length);
        assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
      } finally { fs.rmSync(alone,{recursive:true,force:true}); }
      console.log(engine, 'offline handbook checks passed');
    } finally { await browser.close(); }
  }
})().catch(error => {console.error(error);process.exitCode=1;});
