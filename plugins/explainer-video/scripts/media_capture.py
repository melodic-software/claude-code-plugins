# GENERATED from lib/media-render/media_capture.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
import asyncio
import importlib.util
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any


@dataclass(frozen=True)
class Viewport:
    width: int
    height: int
    scale: float
    band: float | None = None


INSTALL_ARGS = ("-m", "playwright", "install", "--only-shell", "chromium")
INSTALL = "python " + " ".join(INSTALL_ARGS)

FIT = r"""(band) => {
  const main = document.querySelector('main');
  if (!main) return ['the page has no <main> element to measure'];
  const box = main.getBoundingClientRect(), slack = 1, out = [];
  const name = el => el.tagName.toLowerCase() +
    (typeof el.className === 'string' && el.className.trim() ? '.' + el.className.trim().split(/\s+/).join('.') : '');
  const where = (r, area) => {
    const off = [];
    if (r.top < area.top - slack) off.push(`${Math.round(area.top - r.top)} px above`);
    if (r.bottom > area.bottom + slack) off.push(`${Math.round(r.bottom - area.bottom)} px below`);
    if (r.left < area.left - slack) off.push(`${Math.round(area.left - r.left)} px left of`);
    if (r.right > area.right + slack) off.push(`${Math.round(r.right - area.right)} px right of`);
    return off.join(' and ');
  };
  const floor = innerHeight - band;
  if (box.bottom > floor + slack || box.top < -slack)
    out.push(`<main> reaches ${Math.round(box.bottom - floor)} px into the caption band or off the frame`);
  const walk = document.createTreeWalker(main, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT);
  for (let n = walk.nextNode(); n; n = walk.nextNode()) {
    const rects = [];
    if (n.nodeType === 1) rects.push(n.getBoundingClientRect());
    else if (n.textContent.trim()) {
      const range = document.createRange();
      range.selectNodeContents(n);
      rects.push(...range.getClientRects());
    }
    for (const r of rects) {
      if (!r.width || !r.height) continue;
      const off = where(r, box);
      if (off) out.push(`${n.nodeType === 1 ? 'box ' + name(n) : 'text in ' + name(n.parentElement)} lies ${off} the content area`);
    }
  }
  const head = document.querySelector('header');
  if (head) {
    const area = {top: 0, left: 0, right: innerWidth, bottom: box.top};
    for (const el of [head, ...head.querySelectorAll('*')]) {
      const off = where(el.getBoundingClientRect(), area);
      if (off) out.push(`header ${name(el)} lies ${off} the header area`);
    }
  }
  return [...new Set(out)];
}"""


class CaptureError(RuntimeError):
    pass


class ChromiumMissingError(CaptureError):
    pass


ChromiumMissing = ChromiumMissingError


async def _load(browser, html, width, height, scale):
    context = await browser.new_context(
        viewport={"width": width, "height": height},
        device_scale_factor=scale,
        java_script_enabled=False,
        offline=True,
    )
    page = await context.new_page()
    await page.route(
        "**/*",
        lambda route: (
            route.abort()
            if not route.request.url.startswith("data:")
            else route.continue_()
        ),
    )
    await page.set_content(html, wait_until="load")
    return context, page


async def _shoot(browser, html, out, viewport, gate):
    async with gate:
        context, page = await _load(
            browser, html, viewport.width, viewport.height, viewport.scale
        )
        try:
            problems = (
                await page.evaluate(FIT, round(viewport.height * viewport.band))
                if viewport.band is not None
                else None
            )
            if out is not None:
                await page.screenshot(
                    path=str(out), full_page=False, animations="disabled"
                )
        finally:
            await context.close()
    return (Path(out) if out is not None else None), problems


async def _split(browser, render, total, viewport, gate):
    async def fits(a, b):
        return not (await _shoot(browser, render(a, b), None, viewport, gate))[1]

    cuts, start = [], 0
    while start < total:
        good, bad = 1, total - start + 1
        if total - start == 1 or await fits(start, total):
            good = total - start
        else:
            bad = total - start
            while bad - good > 1:
                mid = (good + bad) // 2
                if await fits(start, start + mid):
                    good = mid
                else:
                    bad = mid
        cuts.append((start, start + good))
        start += good
    return await _balance(cuts, total, fits)


async def _balance(cuts, total, fits):
    if len(cuts) < 2:
        return cuts
    k = len(cuts)
    sizes = [total // k + (1 if i < total % k else 0) for i in range(k)]
    even, start = [], 0
    for size in sizes:
        even.append((start, start + size))
        start += size
    if even == cuts:
        return cuts
    for a, b in even:
        if not await fits(a, b):
            return cuts
    return even


async def _browse(work):
    from playwright.async_api import async_playwright

    async with async_playwright() as p:
        browser = await p.chromium.launch()
        try:
            return await work(browser)
        finally:
            await browser.close()


def _run(work):
    if importlib.util.find_spec("playwright") is None:
        raise CaptureError(
            "Playwright for Python is not installed: install the plugin requirements, then run "
            f"`{INSTALL}`"
        )
    try:
        return asyncio.run(_browse(work))
    except Exception as e:
        if "Executable doesn't exist" in str(e):
            raise ChromiumMissing(
                f"Playwright's Chromium is missing: run `{INSTALL}`"
            ) from e
        raise


def install(timeout):
    subprocess.run(  # noqa: S603  # false-positive: argument list, no shell; fixed playwright install arguments
        [sys.executable, *INSTALL_ARGS], check=True, timeout=timeout
    )


def _shoot_all(pages, viewport, concurrency):
    gate = asyncio.Semaphore(concurrency)
    return _run(
        lambda browser: asyncio.gather(
            *(_shoot(browser, h, o, viewport, gate) for h, o in pages)
        )
    )


def capture_checked(pages: Any, viewport: Viewport, concurrency: int = 4) -> Any:
    if viewport.band is None:
        raise TypeError("capture_checked requires viewport.band")
    return _shoot_all(pages, viewport, concurrency)


def capture(pages, width=1920, height=1080, scale=2, concurrency=4):
    shots = _shoot_all(pages, Viewport(width, height, scale), concurrency)
    return [png for png, _ in shots]


def paginate(jobs: Any, viewport: Viewport, concurrency: int = 4) -> Any:
    if viewport.band is None:
        raise TypeError("paginate requires viewport.band")
    if not jobs:
        return []
    gate = asyncio.Semaphore(concurrency)
    return _run(
        lambda browser: asyncio.gather(
            *(_split(browser, render, total, viewport, gate) for render, total in jobs)
        )
    )
