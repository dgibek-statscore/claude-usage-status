import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register, SessionRateLimit } from 'claude-code'

const line = atom({ plugin: 'usage-status', key: 'line' } as const, '')

// One window as kept between sessions: percent used and reset time (ms epoch).
type Win = { pct: number; reset?: number }
type Saved = { five_hour?: Win; seven_day?: Win }

const STORE_KEY = 'last'

let saved: Saved = {}

function bar(pct: number): string {
  const filled = Math.min(10, Math.max(0, Math.round(pct / 10)))
  return '█'.repeat(filled) + '░'.repeat(10 - filled)
}

function until(ms: number): string {
  const mins = Math.max(0, Math.round(ms / 60000))
  const d = Math.floor(mins / 1440)
  const h = Math.floor((mins % 1440) / 60)
  const m = mins % 60
  if (d > 0) return `${d}d ${h}h`
  if (h > 0) return `${h}h${String(m).padStart(2, '0')}m`
  return `${m}m`
}

function mark(pct: number): string {
  if (pct >= 90) return '🔴'
  if (pct >= 70) return '🟡'
  return '🟢'
}

function part(label: string, w: Win | undefined, now: number): string {
  if (!w) return `${label} --`
  let pct = w.pct
  let tail = ''
  if (w.reset !== undefined) {
    if (w.reset <= now) {
      pct = 0
      tail = ' (reset)'
    } else {
      tail = ` · reset za ${until(w.reset - now)}`
    }
  }
  return `${mark(pct)} ${label} ${bar(pct)} ${Math.round(pct)}%${tail}`
}

function toWin(r: SessionRateLimit | undefined): Win | undefined {
  if (!r) return undefined
  const reset = r.resetsAt ? Date.parse(r.resetsAt) : NaN
  return Number.isNaN(reset) ? { pct: r.percentUsed } : { pct: r.percentUsed, reset }
}

function lineText(now: number): string {
  return `${part('Sesja 5h', saved.five_hour, now)}   |   ${part('Tydzień', saved.seven_day, now)}`
}

async function show($: EngineInterface): Promise<void> {
  try {
    const text = lineText(await $.clock.now())
    $.ui.status(text)
    // The same line in the band above the prompt, drawn on every surface.
    await update($, line, () => text)
  } catch {
    // keep the last line on screen
  }
}

// The band's text, built again from the stored reading when the shared line
// is empty (fresh reload, a missed timer), so the row never goes blank.
async function bandText($: EngineInterface): Promise<string> {
  try {
    const text = await read($, line)
    if (text !== '') return text
  } catch {
    // fall through to the stored reading
  }
  try {
    if (!saved.five_hour && !saved.seven_day) {
      const stored = (await $.store.get(STORE_KEY)) as Saved | undefined
      if (stored) saved = stored
    }
  } catch {
    // no stored reading
  }
  let now = 0
  try {
    now = await $.clock.now()
  } catch {
    // without a clock, show the countdown as it was stored
  }
  return lineText(now)
}

async function take($: EngineInterface, limits: SessionRateLimit[]): Promise<void> {
  const five = toWin(limits.find(l => l.kind === 'five_hour'))
  const week = toWin(limits.find(l => l.kind === 'seven_day'))
  if (!five && !week) return
  saved = { five_hour: five ?? saved.five_hour, seven_day: week ?? saved.seven_day }
  try {
    await $.store.set(STORE_KEY, saved)
  } catch {
    // store busy: keep the in-memory copy, the next reading writes it
  }
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    try {
      const stored = (await $.store.get(STORE_KEY)) as Saved | undefined
      if (stored) saved = stored
    } catch {
      // store busy: the first reading fills it
    }
    try {
      const usage = await $.session.usage()
      await take($, usage.rateLimits)
    } catch {
      // no reading yet
    }
    await show($)
    // Keep the countdown and expired windows current while idle.
    $.clock.every(60_000, () => show($))
    await $.command.register({
      name: 'usage-overlay',
      description: 'Open the always-on-top Windows window with the 5h and weekly limits',
    })
    return next(e)
  })

  on('command.run', { command: 'usage-overlay' }, async $ => {
    const dir = `${$.plugin.root}/overlay`
    try {
      const ran = await $.process.run(
        ['wscript.exe', `${dir}/launch.vbs`, `${dir}/usage-overlay.ps1`],
        { timeoutMs: 15_000 },
      )
      if (ran.exitCode !== 0) {
        return { text: `Nie udało się uruchomić okienka (kod ${ran.exitCode}). ${ran.stderr}`.trim() }
      }
      return { text: 'Okienko z limitami uruchomione (prawy górny róg ekranu). Zamkniesz je prawym przyciskiem → Zamknij.' }
    } catch {
      return { text: 'Okienko z limitami działa tylko na Windows.' }
    }
  })

  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    if (e.props.hasSurvey) {
      return next(e)
    }
    const text = await bandText($)
    const { Text } = $.ui.resolve(e)
    return <Text wrap="truncate-end">{text}</Text>
  })

  on('session.measure', async ($, e, next) => {
    if (e.changed.includes('rateLimits')) {
      try {
        await take($, e.rateLimits)
      } catch {
        // keep the previous reading
      }
      await show($)
    }
    return next(e)
  })
}
