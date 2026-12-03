export type UsageLine = string

declare module 'claude-code' {
  interface PluginState {
    'usage-status': { line: UsageLine }
  }
}
