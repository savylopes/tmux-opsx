#!/usr/bin/env bash
# Shared helpers for opsx-guide checks (sourced): a scratch copy of the repo without .git.
scratch_repo() {   # sets COPY
  COPY=$EVAL_TMP/repo-copy; mkdir -p "$COPY"
  ( cd "$EVAL_ROOT" && tar --exclude=.git --exclude=evals --exclude=node_modules -cf - . ) | tar -xf - -C "$COPY"
}
