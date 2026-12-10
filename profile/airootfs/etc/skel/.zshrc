

# BEGIN CATYOS FASTFETCH
if [[ $- == *i* ]] && [[ -t 1 ]] &&
   [[ ${TERM:-dumb} != dumb ]] &&
   [[ -z ${SSH_CONNECTION:-} ]] &&
   [[ -z ${CATYOS_FASTFETCH_SHOWN:-} ]] &&
   command -v fastfetch >/dev/null 2>&1; then

    export CATYOS_FASTFETCH_SHOWN=1
    fastfetch
fi
# END CATYOS FASTFETCH
