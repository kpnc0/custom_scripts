# Requires the official xpzruntime ~/Scripts directory for accurate operations
# xpzlabs 202611281213
copy_from_scripts() {
	cp -rn ~/Scripts/.agents ./ 
}

start_monitor() {
	booder.sh .agents/notify/
}
printf "\e[42m%s\e[0m\n" "v20261128: xpzlabs"
copy_from_scripts
start_monitor

	
