#!/usr/bin/env bash
set -euo pipefail

#uten argument kjører hele pipeline (kombiner, prediker og dashbord)
#med argument kun dashbord 


if [[ "${1:-}" != "--dash" ]]; then
  Rscript kombiner_ny_bankeksport.R
  Rscript prediker.R
fi

quarto preview budsjettdash.qmd
