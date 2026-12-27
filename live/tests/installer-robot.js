// Clicks through the installer like a person: node installer-robot.js URL PICTURES HOW DRIVE
//   HOW    erase-all or use-free-space       DRIVE  where to install, such as vda
// The installer's window shows a web page. This opens the same page and uses the same buttons.
const { chromium } = require('playwright-core');
const [url, pictures, how, drive] = process.argv.slice(2);
const next = '#installation-next-btn', ready = `${next}:not([aria-disabled=true]):not([disabled])`;
const say = text => console.log(text.replace(/\s+/g, ' ').trim());

(async () => {
    const browser = await chromium.launch({ channel: 'chrome' });
    const page = await (await browser.newContext({ viewport: { width: 1280, height: 900 } })).newPage();
    page.setDefaultTimeout(60000);
    let number = 0;
    const picture = name => page.screenshot({ path: `${pictures}/page-${++number}-${name}.png` });
    const where = () => page.evaluate(() => location.hash.replace('#/anaconda-screen-', '') || 'language');
    try {
        await page.goto(url);
        await page.waitForSelector(next, { timeout: 240000 });
        await page.waitForTimeout(3000);
        for (let at = await where(); at !== 'progress'; at = await where()) {
            if (number > 12) throw new Error('Going around in circles');
            say(`--- ${at}`);
            if (at === 'language') {
                await page.waitForSelector(ready);
                // Must be the keyboard that was chosen on the desktop.
                // Read from what is on the screen: the part itself has no fixed name in every version of the installer.
                const change = page.getByText('Change system keyboard layout');
                await change.waitFor();
                say('Keyboard: ' + (await change.locator('../..').innerText()).replace(/\s+/g, ' '));
            } else if (at === 'method') {
                await page.waitForSelector('#anaconda-screen-method-change-destination-button, [id^=anaconda-screen-method-target-disk-]');
                say('Chosen by itself: ' + (await page.locator('[id^=anaconda-screen-method-target-disk-]').allInnerTexts()).join(' + '));
                if (await page.locator('#anaconda-screen-method-change-destination-button').count()) {
                    await page.click('#anaconda-screen-method-change-destination-button');
                    const item = '[id^=anaconda-screen-method-disk-selection-menu-item-]';
                    await page.waitForSelector(item);
                    say('Offered: ' + (await page.locator(item).allInnerTexts()).join(' + '));
                    for (const row of await page.locator(item).all())
                        await row.locator('input[type=checkbox]').setChecked((await row.getAttribute('id')).endsWith(`-${drive}`));
                    await picture('drives');
                    await page.click('#anaconda-screen-method-change-destination-modal button:has-text("Select")');
                }
                await page.click(`#anaconda-screen-method-scenario-${how}`);
            } else if (at === 'accounts') {
                const field = '#anaconda-screen-accounts-create-account-';
                await page.fill(`${field}full-name`, 'Test Person');
                // On leaving this field, it makes a user name from the full name. Then the person changes it.
                await page.press(`${field}full-name`, 'Tab');
                await page.waitForFunction(id => document.querySelector(id).value !== '', `${field}user-name`);
                await page.fill(`${field}user-name`, 'tester');
                await page.fill(`${field}password-field`, 'tester-7-moons');
                await page.fill(`${field}password-confirm-field`, 'tester-7-moons');
            } else if (at === 'review') {
                say(await page.innerText('main'));
                const sure = page.locator('#anaconda-screen-review-next-confirmation-checkbox');
                if (await sure.count()) { say('Asks to be sure: ' + await sure.locator('..').innerText()); await sure.check(); }
            }
            await page.waitForSelector(ready);
            await picture(at);
            await page.click(next);
            const moved = old => (location.hash.replace('#/anaconda-screen-', '') || 'language') !== old;
            // With a warning, it stays on the page until the button is pressed again.
            const warning = page.getByText('to proceed despite');
            await Promise.race([page.waitForFunction(moved, at), warning.waitFor()]);
            if (await where() === at) { say('Warned: ' + await page.innerText('main')); await page.click(next); }
            await page.waitForFunction(moved, at);
            await page.waitForTimeout(1500);
        }
        say('--- installing');
        await page.waitForTimeout(20000); await picture('installing');
        const done = '.anaconda-screen-progress-status-success', broken = '#critical-error-bz-report-modal, #anaconda-screen-progress-installation-error-dialog';
        await page.waitForSelector(`${done}, ${broken}`, { timeout: 1500000 });
        await picture('end');
        if (await page.locator(broken).count()) throw new Error('The installer stopped: ' + await page.locator(broken).first().innerText());
        say(await page.innerText(done));
        // Started from a desktop, this is its only button. It closes the installer, and this page with it.
        await page.click(`${done} button:has-text("Exit to live desktop")`);
        say('--- closed');
        await page.waitForTimeout(3000);
    } catch (error) {
        await picture('stuck').catch(() => {});
        say(`Stuck at ${await where().catch(() => 'an unknown page')}: ${error.message}`);
        say(await page.innerText('body').catch(() => ''));
        process.exitCode = 1;
    }
    await browser.close();
})();
