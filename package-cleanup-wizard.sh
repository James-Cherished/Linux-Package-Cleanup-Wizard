#!/bin/bash
# ============================================================================
# Package Cleanup Wizard - Interactive bloat removal tool
# ============================================================================

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m' # No Color

# Configuration
OUTPUT_DIR="$HOME/Documents"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
PACKAGE_FILE="${OUTPUT_DIR}/packages-by-size-${TIMESTAMP}.txt"
TO_REMOVE_FILE="${OUTPUT_DIR}/packages-to-remove-${TIMESTAMP}.txt"
MAX_PACKAGES=300
BATCH_SIZE=10

# Arrays
declare -a PACKAGES_TO_REMOVE
declare -A PACKAGE_SIZES
declare -A PACKAGE_DESCRIPTIONS

# ============================================================================
# Helper Functions
# ============================================================================

print_header() {
    clear
    echo -e "${MAGENTA}${BOLD}"
    cat << "EOF"
╔═══════════════════════════════════════════════════════════════════════════╗
║                                                                           ║
║       ██████╗  █████╗  ██████╗██╗  ██╗ █████╗  ██████╗ ███████╗         ║
║       ██╔══██╗██╔══██╗██╔════╝██║ ██╔╝██╔══██╗██╔════╝ ██╔════╝         ║
║       ██████╔╝███████║██║     █████╔╝ ███████║██║  ███╗█████╗           ║
║       ██╔═══╝ ██╔══██║██║     ██╔═██╗ ██╔══██║██║   ██║██╔══╝           ║
║       ██║     ██║  ██║╚██████╗██║  ██╗██║  ██║╚██████╔╝███████╗         ║
║       ╚═╝     ╚═╝  ╚═╝ ╚═════╝╚═╝  ╚═╝╚═╝  ╚═╝ ╚═════╝ ╚══════╝         ║
║                                                                           ║
║                   🧹 Cleanup Wizard v2.3 - Streamlined                    ║
║                   Interactive System Bloat Removal                        ║
║                                                                           ║
╚═══════════════════════════════════════════════════════════════════════════╝
EOF
    echo -e "${NC}"
}

print_section() {
    echo -e "\n${CYAN}${BOLD}"
    echo "╔═══════════════════════════════════════════════════════════════════════════╗"
    printf "║  %-73s║\n" "$1"
    echo "╚═══════════════════════════════════════════════════════════════════════════╝"
    echo -e "${NC}\n"
}

format_size() {
    local size=$1
    if [ $size -gt 1048576 ]; then
        echo "$(awk "BEGIN {printf \"%.2f GB\", $size/1048576}")"
    elif [ $size -gt 1024 ]; then
        echo "$(awk "BEGIN {printf \"%.1f MB\", $size/1024}")"
    else
        echo "${size} KB"
    fi
}

spinner() {
    local pid=$1
    local delay=0.075
    local spinstr='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
    echo -n "  "
    while ps -p $pid > /dev/null 2>&1; do
        local temp=${spinstr#?}
        printf "${CYAN}%c${NC}" "$spinstr"
        local spinstr=$temp${spinstr%"$temp"}
        sleep $delay
        printf "\b"
    done
    echo -e "${GREEN}✓${NC}"
}

draw_box() {
    local text="$1"
    local width=75
    local padding=$(( (width - ${#text} - 2) / 2 ))
    
    echo -e "${YELLOW}┌$(printf '─%.0s' {1..75})┐${NC}"
    printf "${YELLOW}│${NC}%${padding}s${BOLD}%s${NC}%$((width - padding - ${#text}))s${YELLOW}│${NC}\n" "" "$text" ""
    echo -e "${YELLOW}└$(printf '─%.0s' {1..75})┘${NC}"
}

# ============================================================================
# Main Functions
# ============================================================================

generate_package_list() {
    print_section "📊 Step 1: Scanning System Packages"
    
    echo -e "${YELLOW}🔍 Analyzing installed packages...${NC}"
    
    dpkg-query -Wf '${Installed-Size}\t${Package}\t${binary:Summary}\n' 2>/dev/null | sort -rn > "$PACKAGE_FILE" &
    spinner $!
    
    # Load into memory for faster access
    local line_count=0
    while IFS=$'\t' read -r size package description; do
        PACKAGE_SIZES["$package"]=$size
        PACKAGE_DESCRIPTIONS["$package"]="$description"
        line_count=$((line_count + 1))
    done < "$PACKAGE_FILE"
    
    local total_size=$(awk '{sum+=$1} END {print sum}' "$PACKAGE_FILE")
    
    echo -e "\n${GREEN}✅ Scan complete!${NC}"
    echo -e "  ${BOLD}•${NC} Total packages found: ${BOLD}${CYAN}${line_count}${NC}"
    echo -e "  ${BOLD}•${NC} Total installed size: ${BOLD}${YELLOW}$(format_size $total_size)${NC}"
    echo -e "  ${BOLD}•${NC} Report saved to: ${DIM}${PACKAGE_FILE}${NC}"
    
    sleep 2
}

show_package_detail() {
    local package=$1
    local size=${PACKAGE_SIZES[$package]}
    local description=${PACKAGE_DESCRIPTIONS[$package]}
    
    echo -e "\n  ${DIM}╭─ Package Details ────────────────────────────────────────────────╮${NC}"
    echo -e "  ${DIM}│${NC} ${BOLD}Name:${NC} $package"
    echo -e "  ${DIM}│${NC} ${BOLD}Size:${NC} $(format_size $size)"
    echo -e "  ${DIM}│${NC} ${BOLD}Description:${NC} $description"
    echo -e "  ${DIM}╰──────────────────────────────────────────────────────────────────╯${NC}"
}

interactive_review() {
    print_section "🔎 Step 2: Interactive Package Review"
    
    local start_index=1
    local continue_review=true
    
    while [ $continue_review = true ] && [ $start_index -le $MAX_PACKAGES ]; do
        clear
        print_header
        
        local end_index=$((start_index + BATCH_SIZE - 1))
        if [ $end_index -gt $MAX_PACKAGES ]; then
            end_index=$MAX_PACKAGES
        fi
        
        draw_box "Reviewing Packages #${start_index} to #${end_index}"
        
        echo -e "\n  ${YELLOW}📦 Packages marked for removal: ${BOLD}${RED}${#PACKAGES_TO_REMOVE[@]}${NC}"
        
        if [ ${#PACKAGES_TO_REMOVE[@]} -gt 0 ]; then
            local marked_size=0
            for pkg in "${PACKAGES_TO_REMOVE[@]}"; do
                marked_size=$((marked_size + PACKAGE_SIZES[$pkg]))
            done
            echo -e "  ${YELLOW}💾 Space to be freed: ${BOLD}${GREEN}$(format_size $marked_size)${NC}"
        fi
        
        echo -e "\n${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
        
        local current_line=0
        local batch_count=0
        local skip_batch=false
        
        while IFS=$'\t' read -r size package description; do
            current_line=$((current_line + 1))
            
            if [ $current_line -ge $start_index ] && [ $current_line -le $end_index ]; then
                batch_count=$((batch_count + 1))
                local formatted_size=$(format_size $size)
                
                # Package header
                echo -e "${BOLD}${MAGENTA}╔═ Package #${current_line} ══════════════════════════════════════════════════════════╗${NC}"
                printf "${BOLD}${MAGENTA}║${NC}  ${BOLD}%-65s${MAGENTA}║${NC}\n" "$package"
                echo -e "${BOLD}${MAGENTA}║${NC}  ${CYAN}Size: ${BOLD}${formatted_size}${NC}$(printf "%$((58 - ${#formatted_size}))s")${MAGENTA}║${NC}"
                
                # Truncate description if too long
                if [ ${#description} -gt 65 ]; then
                    description="${description:0:62}..."
                fi
                printf "${BOLD}${MAGENTA}║${NC}  ${DIM}%-65s${MAGENTA}║${NC}\n" "$description"
                echo -e "${BOLD}${MAGENTA}╚════════════════════════════════════════════════════════════════════════╝${NC}"
                
                # Interactive prompt with clearer labels
                while true; do
                    echo -e "\n  ${YELLOW}❓ What to do with this package?${NC}"
                    echo -e "     ${RED}${BOLD}[d]${NC} Delete  |  ${GREEN}${BOLD}[k]${NC} Keep  |  ${BLUE}${BOLD}[i]${NC} Info  |  ${CYAN}${BOLD}[s]${NC} Skip batch  |  ${MAGENTA}${BOLD}[q]${NC} Quit"
                    echo -en "  ${BOLD}➤${NC} "
                    
                    read -r response < /dev/tty
                    
                    case "$response" in
                        [Dd]|[Dd][Ee][Ll]|[Dd][Ee][Ll][Ee][Tt][Ee])
                            PACKAGES_TO_REMOVE+=("$package")
                            echo -e "\n  ${RED}${BOLD}🗑️  MARKED FOR DELETION${NC}"
                            sleep 0.5
                            break
                            ;;
                        [Kk]|[Kk][Ee][Ee][Pp]|"")
                            echo -e "\n  ${GREEN}${BOLD}✓ KEEPING PACKAGE${NC}"
                            sleep 0.5
                            break
                            ;;
                        [Ii]|[Ii][Nn][Ff][Oo])
                            show_package_detail "$package"
                            continue
                            ;;
                        [Ss]|[Ss][Kk][Ii][Pp])
                            echo -e "\n  ${BLUE}${BOLD}⏭  Skipping to next batch...${NC}"
                            sleep 0.8
                            skip_batch=true
                            break
                            ;;
                        [Qq]|[Qq][Uu][Ii][Tt])
                            echo -e "\n  ${MAGENTA}${BOLD}👋 Ending review early...${NC}"
                            sleep 0.5
                            continue_review=false
                            break
                            ;;
                        *)
                            echo -e "  ${RED}❌ Invalid choice. Please enter: d (delete), k (keep), i (info), s (skip), or q (quit)${NC}"
                            continue
                            ;;
                    esac
                done
                
                # Break out of package loop if skip or quit was selected
                if [ "$skip_batch" = true ] || [ "$continue_review" = false ]; then
                    break
                fi
                
                echo -e "\n${DIM}$(printf '─%.0s' {1..77})${NC}\n"
            fi
            
            if [ $batch_count -ge $BATCH_SIZE ]; then
                break
            fi
        done < "$PACKAGE_FILE"
        
        # Check if we should continue
        if [ $continue_review = false ]; then
            break
        fi
        
        start_index=$((end_index + 1))
        
        if [ $start_index -gt $MAX_PACKAGES ]; then
            echo -e "\n${YELLOW}📍 Reached review limit (${MAX_PACKAGES} packages)${NC}"
            sleep 1
            break
        fi
        
        # Automatically continue to next batch (removed the Y/n prompt)
    done
}

remove_packages() {
    print_section "🗑️  Step 3: Package Removal"
    
    if [ ${#PACKAGES_TO_REMOVE[@]} -eq 0 ]; then
        draw_box "No Packages Selected"
        echo -e "\n  ${GREEN}${BOLD}✓ No packages marked for removal.${NC}"
        echo -e "  ${DIM}Your system remains unchanged.${NC}\n"
        return
    fi
    
    draw_box "Removal Summary"
    
    echo -e "\n  ${YELLOW}${BOLD}Packages marked for DELETION:${NC}\n"
    
    local total_size=0
    local count=0
    
    for package in "${PACKAGES_TO_REMOVE[@]}"; do
        count=$((count + 1))
        local size=${PACKAGE_SIZES[$package]}
        total_size=$((total_size + size))
        printf "    ${DIM}%3d.${NC} ${RED}🗑️${NC}  %-38s ${CYAN}%10s${NC}\n" $count "$package" "$(format_size $size)"
    done
    
    echo -e "\n  ${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "  ${BOLD}Total packages to DELETE:${NC} ${RED}${BOLD}${#PACKAGES_TO_REMOVE[@]}${NC}"
    echo -e "  ${BOLD}Disk space to free:${NC} ${GREEN}${BOLD}$(format_size $total_size)${NC}"
    echo -e "  ${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
    
    # Save removal list
    printf '%s\n' "${PACKAGES_TO_REMOVE[@]}" > "$TO_REMOVE_FILE"
    echo -e "  ${DIM}Removal list saved: ${TO_REMOVE_FILE}${NC}\n"
    
    # Final confirmation
    echo -e "  ${RED}${BOLD}⚠️  WARNING: This action CANNOT be undone!${NC}"
    echo -e "  ${RED}${BOLD}⚠️  These ${#PACKAGES_TO_REMOVE[@]} packages will be permanently DELETED from your system.${NC}"
    echo -en "\n  ${YELLOW}${BOLD}Type 'DELETE' (all caps) to confirm removal:${NC} "
    
    read -r final_confirm < /dev/tty
    
    if [[ "$final_confirm" == "DELETE" ]]; then
        echo -e "\n${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        echo -e "${YELLOW}${BOLD}🚀 Starting removal process...${NC}\n"
        
        sudo apt purge "${PACKAGES_TO_REMOVE[@]}" -y
        
        echo -e "\n${YELLOW}${BOLD}🧹 Cleaning up orphaned dependencies...${NC}\n"
        sudo apt autoremove --purge -y
        sudo apt autoclean
        
        print_section "✨ Cleanup Complete!"
        
        echo -e "  ${GREEN}${BOLD}✅ Successfully DELETED ${#PACKAGES_TO_REMOVE[@]} packages!${NC}"
        echo -e "  ${GREEN}${BOLD}💾 Freed approximately $(format_size $total_size)${NC}\n"
        
        echo -e "  ${CYAN}${BOLD}Current disk usage:${NC}"
        echo -e "  ${DIM}┌────────────────────────────────────────────────────────────────┐${NC}"
        df -h / | grep -E '(Filesystem|/$)' | awk '{printf "  '"${DIM}"'│'"${NC}"' %-62s '"${DIM}"'│'"${NC}"'\n", $0}'
        echo -e "  ${DIM}└────────────────────────────────────────────────────────────────┘${NC}\n"
    else
        echo -e "\n  ${GREEN}${BOLD}✓ Removal cancelled.${NC} ${DIM}(You typed '${final_confirm}' instead of 'DELETE')${NC}"
        echo -e "  ${DIM}No changes made to your system.${NC}\n"
    fi
}

# ============================================================================
# Main Execution
# ============================================================================

main() {
    print_header
    
    echo -e "${CYAN}This wizard will help you identify and remove heavy packages from your system.${NC}"
    echo -e "${CYAN}You'll review the top ${BOLD}${MAX_PACKAGES}${NC}${CYAN} packages in batches of ${BOLD}${BATCH_SIZE}${NC}${CYAN}.${NC}\n"
    
    echo -e "${DIM}Features:${NC}"
    echo -e "  ${BOLD}•${NC} Review packages sorted by size"
    echo -e "  ${BOLD}•${NC} View detailed package information"
    echo -e "  ${BOLD}•${NC} Mark packages for ${RED}${BOLD}deletion${NC} or ${GREEN}${BOLD}keep${NC} them"
    echo -e "  ${BOLD}•${NC} Skip batches or quit anytime with ${CYAN}${BOLD}[s]${NC} or ${MAGENTA}${BOLD}[q]${NC}"
    echo -e "  ${BOLD}•${NC} Safe removal with confirmation\n"
    
    echo -en "${YELLOW}${BOLD}Ready to begin?${NC} [${GREEN}${BOLD}Y${NC}/${RED}${BOLD}n${NC}]: "
    
    read -r start_confirm
    
    if [[ $start_confirm =~ ^[Nn]$ ]]; then
        echo -e "\n${RED}Cancelled.${NC}\n"
        exit 0
    fi
    
    # Execute workflow
    generate_package_list
    interactive_review
    remove_packages
    
    # Final message
    echo -e "${MAGENTA}${BOLD}"
    cat << "EOF"
  ╔═══════════════════════════════════════════════════════════════════════════╗
  ║                                                                           ║
  ║               Thank you for using Package Cleanup Wizard! 🎉              ║
  ║                                                                           ║
  ╚═══════════════════════════════════════════════════════════════════════════╝
EOF
    echo -e "${NC}"
    echo -e "  ${CYAN}Reports saved in:${NC} ${DIM}${OUTPUT_DIR}/${NC}\n"
}

# Run the wizard
main
