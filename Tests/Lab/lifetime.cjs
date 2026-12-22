// Guest only. Never attach the lifetime protocol to descendant stdin.
if (process.env.LA14_OWNER && require('node:worker_threads').isMainThread) {
  delete process.env.LA14_OWNER
  process.stdin.once('end', () => {
    require('node:fs').appendFileSync('/Users/admin/lab/eof', process.pid+' EOF\n')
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
