


# CatyOS default interactive terminal prompt.
if [[ $- == *i* ]]; then
    PS1='\[\e[32m\]\u@\h:\w\[\e[0m\]\$ '
fi
