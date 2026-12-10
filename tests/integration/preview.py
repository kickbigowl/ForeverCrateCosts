from pathlib import Path
import shutil
from playwright.sync_api import sync_playwright
page_path=(Path(__file__).resolve().parents[2]/"dist/ForeverCrateCosts-preview.html").as_uri()
with sync_playwright() as pw:
    browser=pw.chromium.launch(executable_path=shutil.which("google-chrome") or shutil.which("chromium"),args=["--no-sandbox"])
    page=browser.new_page(viewport={"width":1280,"height":800})
    errors=[]
    page.on("pageerror",lambda e: errors.append(str(e)))
    page.goto(page_path)
    assert page.locator("button[data-toggle]").count()==30
    assert page.locator("button[data-toggle] .item-icon").count()==30
    assert page.locator("td.goods .item-icon").count()==30
    page.screenshot(path=str(Path(__file__).resolve().parents[2]/"dist/ForeverCrateCosts-preview.png"))
    page.locator("#search").fill("мироцвет")
    assert page.locator("button[data-toggle]").count()==1
    page.locator("button[data-toggle]").click()
    page.locator("[data-variant]").select_option("0")
    for item,q in [(248682,1),(2447,20)]:
        elem=page.locator(f'input[data-item="{item}"]')
        elem.fill(str(q));elem.dispatch_event("change")
    assert page.locator("#rows tr").first.locator("td").nth(2).inner_text()=="1"
    page.locator("#ready").check()
    page.locator("[data-pick]").check()
    page.locator("#openPlan").click()
    page.locator("button[data-change='1']").click()
    material=page.locator('input[data-item="2447"]')
    material.fill("25"); material.dispatch_event("change")
    assert "Нужно 40 · Есть 25 · Докупить 15" in page.locator('[data-need="2447"]').inner_text()
    page.locator("#openPlan").click()
    page.locator("#ready").uncheck()
    page.locator("summary").click()
    assert "№10" in page.locator(".history").inner_text()
    page.locator("#source").select_option("real")
    page.locator("#sort").select_option("name")
    page.locator("#direction").click()
    page.locator("#owned").check()
    page.locator("summary").click()
    assert "Дневной диапазон" in page.locator(".history").inner_text()
    page.locator("#quests").click()
    page.locator("#owned").uncheck();page.locator("#search").fill("94237")
    assert page.locator("button[data-toggle]").count()==1
    page.locator("#sort").select_option("rep")
    assert page.locator("#priceHead").inner_text()=="За 100 реп."
    assert page.locator("[data-pick]").is_disabled()
    assert "Статус неизвестен" in page.locator("#rows").inner_text()
    assert not errors,errors
    browser.close()
    print("PASS: browser search, sort, sections, inventory, alternatives, history and both data sources")
