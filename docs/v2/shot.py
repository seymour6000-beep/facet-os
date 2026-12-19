import asyncio,sys
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--allow-file-access-from-files'])
        pg=await b.new_page(viewport={'width':3440,'height':1440})
        for i,k in enumerate(sys.argv[1:],1):
            await pg.goto(f'file:///home/claude/v2tools/v2.html#{k}'); await pg.reload(); await pg.wait_for_timeout(400)
            await pg.screenshot(path=f'shots/{i:02d}-{k}.png')
        await b.close()
asyncio.run(main())
