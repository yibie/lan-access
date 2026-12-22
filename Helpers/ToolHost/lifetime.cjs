// Managed tools only. Never attach the lifetime protocol to descendant stdin.
if (process.env.LANACCESS_OWNER && require('node:worker_threads').isMainThread) {
  delete process.env.LANACCESS_OWNER
  process.stdin.once('end', () => {
    if (process.env.PASEO_HOME) {
      const {NODE_OPTIONS, ...env} = process.env
      require('node:child_process').spawn(process.execPath,
        [process.argv[1], 'daemon', 'stop', '--home', env.PASEO_HOME],
        {env, stdio:'ignore'})
    } else process.kill(process.pid, 'SIGTERM')
  })
  process.stdin.resume()
  process.stdin.unref()
}
