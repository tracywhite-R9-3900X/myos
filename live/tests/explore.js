// What does the installer offer when another system fills the drive? node explore.js URL PICTURES
const { chromium } = require('playwright-core');
const [url, pictures] = process.argv.slice(2);
const say = t => console.log(t.replace(/\s+/g, ' ').trim());
const next = '#installation-next-btn', ready = `${next}:not([aria-disabled=true]):not([disabled])`;
(async () => {
    const browser = await chromium.launch({ channel: 'chrome' });
    const page = await (await browser.newContext({ viewport: { width: 1280, height: 900 } })).newPage();
    page.setDefaultTimeout(40000);
    let n = 0; const picture = name => page.screenshot({ path: `${pictures}/x${++n}-${name}.png` });
    try {
        await page.goto(url); await page.waitForSelector(next, { timeout: 240000 }); await page.waitForTimeout(3000);
        await page.waitForSelector(ready); await page.click(next); await page.waitForTimeout(4000);
        for (const drive of ['vda', 'vdb']) {
            say('=== ' + drive);
            await page.click('#anaconda-screen-method-change-destination-button');
            const item = '[id^=anaconda-screen-method-disk-selection-menu-item-]'; await page.waitForSelector(item);
            for (const row of await page.locator(item).all()) await row.locator('input[type=checkbox]').setChecked((await row.getAttribute('id')).endsWith(`-${drive}`));
            await page.click('#anaconda-screen-method-change-destination-modal button:has-text("Select")');
            await page.waitForTimeout(4000); await picture(drive + '-method'); say(await page.innerText('main'));
            await page.click('#anaconda-screen-method-scenario-use-free-space'); await page.waitForTimeout(1500); await picture(drive + '-share');
            say('Next is ready: ' + await page.locator(ready).count());
            await page.click(next); await page.waitForTimeout(6000); await picture(drive + '-next'); say(await page.innerText('body'));
            for (const b of await page.locator('button[aria-label=shrink], button[aria-label=delete]').all())
                say((await b.getAttribute('aria-label')) + ' disabled=' + (await b.getAttribute('aria-disabled')) + ' row=' + await b.locator('xpath=ancestor::tr').innerText());
            const can = page.locator('button[aria-label=shrink]:not([aria-disabled=true])');
            if (await can.count()) { await can.last().click(); await page.waitForTimeout(1500); await picture(drive + '-shrink'); await page.keyboard.press('Escape'); }
            await page.click('button:has-text("Cancel")'); await page.waitForTimeout(2000);
        }
    } catch (e) { await picture('stuck'); say('STUCK ' + e.message); say(await page.innerText('body')); }
    await browser.close();
})();
