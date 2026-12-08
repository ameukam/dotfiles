---
description: Run or watch a long job detached and wake this session when it ends
argument-hint: "<command | pid [logfile]>"
---
Watch this job and wake me when it ends: $@

1. If the argument is a command, start it detached with the `bash` tool so the usual permission checks apply, logging under `/tmp/pi-watch/`:
   `mkdir -p /tmp/pi-watch; L=/tmp/pi-watch/$(date +%Y%m%d-%H%M%S); ( ( <command> ) ; echo $? > $L.exit ) > $L.log 2>&1 < /dev/null & echo "PID=$! LOG=$L.log EXIT=$L.exit"`
   Run that line exactly once with only `<command>` substituted, and never kill or restart the job yourself.
   If it is a PID, use it as is, with the log file if one was given. Tell me the PID and the LOG and EXIT paths.
2. Launch exactly one async subagent: agent `scout`, the cheapest model in my enabled models, and `options: { timeoutMs: 14400000 }` as a number (4 hours; raise it if the job may run longer). Its task, with the PID and paths filled in literally: run the single bash call `while kill -0 <PID> 2>/dev/null; do sleep 15; done; echo "exit=$(cat <EXIT> 2>/dev/null || echo unknown)"; tail -n 60 <LOG>` and report its output verbatim. It must not change anything.
3. End your turn right away. Do not poll, sleep, or call `bg_wait`.

When the result arrives, tell me in a few lines whether the job succeeded, quote the lines that matter (the error, the failing test, the plan summary), and recommend one next step. Take no further gated action on the result without my OK.
