"""Run with Playwright and Chrome on macOS. Uses an isolated browser profile."""
from pathlib import Path

from playwright.sync_api import sync_playwright

url = Path(__file__).with_name('Telarmux.html').resolve().as_uri()
with sync_playwright() as pw:
    browser = pw.chromium.launch(channel='chrome', headless=True)
    page = browser.new_page(viewport={'width': 1360, 'height': 840}, offline=True)
    page.set_default_timeout(2500)
    errors = []
    page.on('pageerror', lambda e: errors.append(str(e)))
    page.goto(url)
    assert page.is_visible('#panes')
    assert page.is_visible('#boardLink'), 'missing Kanban entry in the terminal'
    page.click('#boardLink')
    assert page.locator('.lane').count() == 4
    page.click('#newCard')
    page.fill('#taskTitle', 'Validar el alta de clientes')
    page.select_option('#owner', '1')
    page.fill('#stepText', 'Verificar tasas')
    page.press('#stepText', 'Enter')
    page.click('#saveCard')
    card = page.locator('.card', has_text='Validar el alta de clientes')
    start = page.inner_text('#progressLabel')
    card.drag_to(page.locator('.lane').last)
    assert page.locator('.lane:last-child .card', has_text='Validar el alta de clientes').count() == 1
    assert page.inner_text('#progressLabel') != start
    page.reload()
    page.click('#boardLink')
    assert page.locator('.lane:last-child .card', has_text='Validar el alta de clientes').count() == 1
    card.click()
    page.check('#steps input[type=checkbox]')
    page.fill('#commentText', 'Lista la revisión')
    page.click('#saveCard')
    page.fill('#boardQuery', 'alta de clientes')
    assert page.locator('.card').count() == 1
    page.click('#timelineBtn')
    assert page.locator('.timeRow').count() == 1
    page.click('.timeRow')
    assert page.is_checked('#steps input[type=checkbox]')
    assert 'Lista la revisión' in page.inner_text('#comments')
    page.click('#openTerminal')
    assert 'API de pagos' in page.inner_text('#tabs') and page.is_visible('#panes')
    page.click('#boardLink')
    page.click('#fold')
    page.click('#mode')
    page.set_viewport_size({'width': 390, 'height': 760})
    page.click('#newCard')
    assert page.is_visible('#saveCard')
    page.keyboard.press('Escape')
    assert not page.is_visible('#taskEditor')
    page.click('#backTerminal')
    page.click('#search')
    page.fill('#pop input', 'Sitio web')
    assert page.locator('#results button').count() == 2
    page.press('#pop input', 'Enter')
    assert page.locator('#tabs .active').inner_text() == 'Sitio web', 'exact session before transcript'
    assert not errors, errors
    browser.close()
    print('PASS offline Kanban, drag, progress, reload, assignment, subtasks, note, search, timeline, mobile')
