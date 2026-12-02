
#PS1='\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
# =================================================================
# Welcome messages (Mistral Autumn Theme)
# =================================================================
if [ -z "$BASH_IS_LOGIN" ]; then
    # Define Mistral colors for standard echo output
    c_orange="\e[38;5;208m"
    c_sand="\e[38;5;223m"
    c_cream="\e[38;5;253m"
    c_reset="\e[0m"

    echo -e "${c_orange}System:${c_reset} ${c_sand}$(uname -sr)${c_reset}"
    echo -e "${c_orange}Uptime:${c_reset} ${c_sand}$(uptime -p)${c_reset}"
    echo -e "${c_orange}Kernel:${c_reset} ${c_sand}$(uname -r)${c_reset}"
    echo -e "${c_cream}$(date +'%A, %B %d, %Y at %H:%M:%S')${c_reset}\n"
    
    export BASH_IS_LOGIN=1
fi


# =================================================================
# ~/.mistral_prompt.sh
# Smart Post-Command Display Decider
# =================================================================
function _custom_update_prompt() {
    local exit_status=$?

    local bg_orange="\[\e[48;5;208m\]"
    local bg_sand="\[\e[48;5;223m\]"
    local bg_slate="\[\e[48;5;236m\]"
    local fg_black="\[\e[38;5;232m\]"
    local fg_cream="\[\e[38;5;253m\]"
    local fg_orange="\[\e[38;5;208m\]"
    local fg_red="\[\e[38;5;196m\]"
    local reset="\[\e[0m\]"
	
    if [ $exit_status -eq 0 ] ; then
        # SUCCESS: Render all the graphics
        local block1="${bg_orange}${fg_black} (VXL) ${reset}"
        local block2="${bg_sand}${fg_black} bash ${reset}"
        local block3="${bg_slate}${fg_cream} \h/\u ${reset}"
        local line1="${block1}${block2}${block3}"
        
        local line2="${fg_cream}[ \W ]${reset}"
        local line3="${fg_orange}❯${reset}"

        PS1="\n${line1}\n${line2}\n${line3} "
    else
        PS1="\n${fg_red}❯${reset} "
    fi
}
