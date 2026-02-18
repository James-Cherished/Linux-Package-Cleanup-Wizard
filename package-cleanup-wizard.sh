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
SORT_MODE="size"   # "size" or "date"
ONLINE_LOOKUP=false

# Arrays
declare -a PACKAGES_TO_REMOVE
declare -A PACKAGE_SIZES
declare -A PACKAGE_DESCRIPTIONS
declare -A PACKAGE_INSTALLED   # first install date from dpkg.log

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
║                   🧹 Cleanup Wizard v2.6 - Streamlined                    ║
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

select_sort_mode() {
    local options=("📦 Sort by size (largest first)" "🕒 Sort by last installed date (newest first)")
    local selected=0
    local num_options=${#options[@]}
    local online_checked=false

    draw_box "How would you like to sort packages?"
    echo -e "\n  ${CYAN}${BOLD}Use ↑ ↓ to move, Space to toggle option, Enter to confirm:${NC}\n"

    tput sc 2>/dev/null
    tput civis 2>/dev/null

    _print_menu() {
        tput rc 2>/dev/null
        for i in "${!options[@]}"; do
            tput el 2>/dev/null
            if [ $i -eq $selected ]; then
                echo -e "  ${GREEN}${BOLD}▶  ${options[$i]}${NC}"
            else
                echo -e "     ${DIM}${options[$i]}${NC}"
            fi
        done
        echo -e ""
        tput el 2>/dev/null
        echo -e "  ${DIM}──────────────────────────────────────────────────────────────────${NC}"
        tput el 2>/dev/null
        if [ "$online_checked" = true ]; then
            echo -e "     ${GREEN}${BOLD}[✓]${NC} 🌐 Enable online package lookup ${DIM}(Debian packages website)${NC}"
        else
            echo -e "     ${DIM}[ ] 🌐 Enable online package lookup (Debian packages website)${NC}"
        fi
    }

    _print_menu

    while true; do
        IFS= read -rsn1 key < /dev/tty
        if [[ $key == $'\x1b' ]]; then
            read -rsn2 -t 0.1 key2 < /dev/tty
            key+="$key2"
        fi

        case "$key" in
            $'\x1b[A'|$'\x1b[D')
                selected=$(( (selected - 1 + num_options) % num_options ))
                _print_menu ;;
            $'\x1b[B'|$'\x1b[C')
                selected=$(( (selected + 1) % num_options ))
                _print_menu ;;
            ' ')  # Space — toggle checkbox
                if [ "$online_checked" = true ]; then
                    online_checked=false
                else
                    online_checked=true
                fi
                _print_menu ;;
            '')   # Enter
                break ;;
        esac
    done

    # Advance cursor past menu lines (options + blank + divider + checkbox = num_options + 3)
    tput rc 2>/dev/null
    for i in $(seq 1 $(( num_options + 3 ))); do tput cud1 2>/dev/null; done
    echo
    tput cnorm 2>/dev/null
    tput sgr0 2>/dev/null

    if [ $selected -eq 0 ]; then
        SORT_MODE="size"
        echo -e "\n  ${GREEN}${BOLD}✓ Sort by size${NC}"
    else
        SORT_MODE="date"
        echo -e "\n  ${GREEN}${BOLD}✓ Sort by last installed date${NC}"
    fi
    if [ "$online_checked" = true ]; then
        ONLINE_LOOKUP=true
        echo -e "  ${GREEN}${BOLD}✓ Online lookup enabled${NC}\n"
    else
        echo -e "  ${DIM}  Online lookup disabled${NC}\n"
    fi

    sleep 0.8
}

generate_package_list() {
    print_section "📊 Step 1: Scanning System Packages"
    
    echo -e "${YELLOW}🔍 Analyzing installed packages...${NC}"
    
    if [ "$SORT_MODE" = "date" ]; then
        # Build a list sorted by last installed date (newest first)
        # Use find -printf (no external stat per file) + awk join with dpkg-query bulk output
        echo -en "  ${CYAN}⏳ Building install-date index...${NC}"
        _tmp_mtimes=$(mktemp)
        # find -printf '%T@' gives mtime as Unix epoch float, fast (no stat spawn)
        find /var/lib/dpkg/info -maxdepth 1 -name "*.list" \
            -printf '%T@ %f\n' \
        | awk '{mt=int($1); pkg=$2; sub(/\.list$/,"",pkg); print mt "\t" pkg}' \
        > "$_tmp_mtimes"
        echo -e " ${GREEN}✓${NC}"

        echo -en "  ${CYAN}⏳ Querying package database...${NC}"
        dpkg-query -Wf '${Installed-Size}\t${Package}\t${binary:Summary}\n' 2>/dev/null \
        | awk -v mtfile="$_tmp_mtimes" '
            BEGIN {
                while ((getline line < mtfile) > 0) {
                    split(line, a, "\t")
                    mtime[a[2]] = a[1]
                }
            }
            {
                split($0, f, "\t")
                pkg = f[2]
                mt = (pkg in mtime) ? mtime[pkg] : 0
                print mt "\t" $0
            }
        ' | sort -rn | cut -f2- > "$PACKAGE_FILE"
        rm -f "$_tmp_mtimes"
        echo -e "  ${GREEN}✓ Done${NC}"
    else
        dpkg-query -Wf '${Installed-Size}\t${Package}\t${binary:Summary}\n' 2>/dev/null | sort -rn > "$PACKAGE_FILE" &
        spinner $!
    fi
    
    # Load into memory for faster access
    local line_count=0
    while IFS=$'\t' read -r size package description; do
        PACKAGE_SIZES["$package"]=$size
        PACKAGE_DESCRIPTIONS["$package"]="$description"
        line_count=$((line_count + 1))
    done < "$PACKAGE_FILE"
    
    local total_size=$(awk '{sum+=$1} END {print sum}' "$PACKAGE_FILE")

    # Build installed-date lookup from dpkg logs (first install event per package)
    # Write to temp file to avoid subshell scoping issues with the pipe
    local _tmp_installed
    _tmp_installed=$(mktemp)
    (zcat /var/log/dpkg.log.*.gz 2>/dev/null; cat /var/log/dpkg.log 2>/dev/null) \
    | awk '/^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} install /{
        pkg=$4; sub(/:.*$/,"",pkg)
        if (!(pkg in first)) first[pkg]=$1" "$2
    } END { for (p in first) print p "\t" first[p] }' > "$_tmp_installed"
    while IFS=$'\t' read -r pkg idate; do
        PACKAGE_INSTALLED["$pkg"]="$idate"
    done < "$_tmp_installed"
    rm -f "$_tmp_installed"
    # Fallback: for packages not in dpkg.log, use .list mtime via single bulk find pass
    local _tmp_fallback
    _tmp_fallback=$(mktemp)
    find /var/lib/dpkg/info -maxdepth 1 -name "*.list" \
        -printf '%T+ %f\n' \
    | awk '{
        # %T+ gives ISO datetime like 2024-03-15+09:42:11
        dt=$1; pkg=$2
        gsub(/\+/, " ", dt)     # replace + with space -> "2024-03-15 09:42:11"
        sub(/\.[0-9]+$/, "", dt) # strip sub-seconds
        sub(/\.list$/, "", pkg)
        print pkg "\t" dt
    }' > "$_tmp_fallback"
    while IFS=$'\t' read -r pkg mdate; do
        if [ -z "${PACKAGE_INSTALLED[$pkg]}" ]; then
            PACKAGE_INSTALLED["$pkg"]="~${mdate} (est.)"
        fi
    done < "$_tmp_fallback"
    rm -f "$_tmp_fallback"

    echo -e "\n${GREEN}✅ Scan complete!${NC}"
    echo -e "  ${BOLD}•${NC} Total packages found: ${BOLD}${CYAN}${line_count}${NC}"
    echo -e "  ${BOLD}•${NC} Total installed size: ${BOLD}${YELLOW}$(format_size $total_size)${NC}"
    echo -e "  ${BOLD}•${NC} Report saved to: ${DIM}${PACKAGE_FILE}${NC}"
    
    sleep 2
}

show_package_detail() {
    local package=$1
    local size=${PACKAGE_SIZES[$package]}

    # Fetch rich info from apt-cache
    local apt_info
    apt_info=$(apt-cache show "$package" 2>/dev/null | head -60)

    local version section homepage depends long_desc
    version=$(echo "$apt_info"  | grep -m1 '^Version:'    | sed 's/Version: //')
    section=$(echo "$apt_info"  | grep -m1 '^Section:'    | sed 's/Section: //')
    homepage=$(echo "$apt_info" | grep -m1 '^Homepage:'   | sed 's/Homepage: //')
    depends=$(echo "$apt_info"  | grep -m1 '^Depends:'    | sed 's/Depends: //')
    # Long description: lines after the first Description: line that start with a space
    long_desc=$(echo "$apt_info" | awk '/^Description/{found=1; next} found && /^ /{print substr($0,2)}' | head -6)

    # Install date from dpkg info list mtime
    local listfile="/var/lib/dpkg/info/${package}.list"
    local install_date="unknown"
    if [ -f "$listfile" ]; then
        install_date=$(stat -c '%y' "$listfile" 2>/dev/null | cut -d'.' -f1)
    fi

    # Reverse dependencies (what depends on this package)
    local rdeps
    rdeps=$(apt-cache rdepends --installed "$package" 2>/dev/null \
        | grep -v "^Reverse Depends:" | grep -v "^$package" \
        | grep -v '^ |' | sed 's/^  //' | sort -u | head -5 | tr '\n' ', ' | sed 's/, $//')

    local W=68  # inner content width
    local line="$(printf '─%.0s' $(seq 1 $W))"

    echo -e "\n  ${CYAN}${BOLD}╭─ 📋 Package Details ${line:20}╮${NC}"

    _detail_row() {
        local label="$1" value="$2"
        printf "  ${CYAN}│${NC} ${BOLD}%-14s${NC} %-52s ${CYAN}│${NC}\n" "$label" "$value"
    }

    _detail_row "Name:"        "$package"
    _detail_row "Version:"     "${version:-n/a}"
    _detail_row "Section:"     "${section:-n/a}"
    _detail_row "Size:"        "$(format_size $size)"
    local first_install="${PACKAGE_INSTALLED[$package]:-n/a}"
    _detail_row "Installed:"   "$first_install"
    _detail_row "Updated:"     "$install_date"

    # Online lookup — fetch short description from Debian packages website
    if [ "$ONLINE_LOOKUP" = true ]; then
        echo -e "  ${CYAN}├$(printf '─%.0s' $(seq 1 $W))┤${NC}"
        printf "  ${CYAN}│${NC} ${BOLD}%-14s${NC} %-52s ${CYAN}│${NC}\n" "Web:" ""
        local web_desc
        web_desc=$(curl -s --max-time 6 "https://packages.debian.org/sid/${package}" \
            | grep -oP '(?<=<meta name="Description" content=")[^"]*' | head -1)
        if [ -n "$web_desc" ]; then
            echo "$web_desc" | fold -s -w 64 | head -4 | while IFS= read -r wline; do
                printf "  ${CYAN}│${NC}   ${DIM}%-65s${NC} ${CYAN}│${NC}\n" "$wline"
            done
        else
            printf "  ${CYAN}│${NC}   ${DIM}%-65s${NC} ${CYAN}│${NC}\n" "(No result found)"
        fi
    fi
    if [ -n "$homepage" ]; then
        _detail_row "Homepage:"    "${homepage:0:52}"
    fi

    echo -e "  ${CYAN}├$(printf '─%.0s' $(seq 1 $W))┤${NC}"

    # Dependencies (wrap at 52 chars)
    if [ -n "$depends" ]; then
        printf "  ${CYAN}│${NC} ${BOLD}%-14s${NC} %-52s ${CYAN}│${NC}\n" "Depends:" ""
        echo "$depends" | fold -s -w 64 | head -4 | while IFS= read -r dep_line; do
            printf "  ${CYAN}│${NC}   ${DIM}%-65s${NC} ${CYAN}│${NC}\n" "$dep_line"
        done
    fi

    # Reverse deps
    if [ -n "$rdeps" ]; then
        printf "  ${CYAN}│${NC} ${BOLD}%-14s${NC} %-52s ${CYAN}│${NC}\n" "Used by:" "${rdeps:0:52}"
    fi

    echo -e "  ${CYAN}├$(printf '─%.0s' $(seq 1 $W))┤${NC}"

    # Long description
    printf "  ${CYAN}│${NC} ${BOLD}%-14s${NC} %-52s ${CYAN}│${NC}\n" "Description:" ""
    if [ -n "$long_desc" ]; then
        echo "$long_desc" | fold -s -w 64 | head -6 | while IFS= read -r desc_line; do
            printf "  ${CYAN}│${NC}   ${DIM}%-65s${NC} ${CYAN}│${NC}\n" "$desc_line"
        done
    else
        printf "  ${CYAN}│${NC}   ${DIM}%-65s${NC} ${CYAN}│${NC}\n" "${PACKAGE_DESCRIPTIONS[$package]}"
    fi

    echo -e "  ${CYAN}╰$(printf '─%.0s' $(seq 1 $W))╯${NC}\n"
}

interactive_review() {
    print_section "🔎 Step 2: Interactive Package Review"
    
    local start_index=1
    local continue_review=true
    local jump_to=0      # declared OUTSIDE outer loop so it persists across continue
    local came_from=0    # declared OUTSIDE outer loop so it persists across continue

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
        
        # Load current batch into arrays for bidirectional navigation
        declare -a batch_sizes=()
        declare -a batch_packages=()
        declare -a batch_descs=()
        declare -a batch_lines=()

        local current_line=0
        local batch_count=0
        while IFS=$'\t' read -r size package description; do
            current_line=$((current_line + 1))
            if [ $current_line -ge $start_index ] && [ $current_line -le $end_index ]; then
                batch_sizes+=("$size")
                batch_packages+=("$package")
                batch_descs+=("$description")
                batch_lines+=("$current_line")
                batch_count=$((batch_count + 1))
            fi
            if [ $batch_count -ge $BATCH_SIZE ]; then break; fi
        done < "$PACKAGE_FILE"

        local skip_batch=false
        local bi=0  # batch index
        # jump_to and came_from are declared outside the loop to persist across iterations
        while [ $bi -lt ${#batch_packages[@]} ]; do
            local size="${batch_sizes[$bi]}"
            local package="${batch_packages[$bi]}"
            local description="${batch_descs[$bi]}"
            local lineno="${batch_lines[$bi]}"
            local formatted_size
            formatted_size=$(format_size "$size")

            # Redraw screen header for each package (clean slate)
            clear
            print_header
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

            # Package header
            local pkg_installed="${PACKAGE_INSTALLED[$package]:-n/a}"
            local inst_line="Installed: ${pkg_installed}"
            echo -e "${BOLD}${MAGENTA}╔═ Package #${lineno} ══════════════════════════════════════════════════════════╗${NC}"
            printf "${BOLD}${MAGENTA}║${NC}  ${BOLD}%-65s${MAGENTA}║${NC}\n" "$package"
            echo -e "${BOLD}${MAGENTA}║${NC}  ${CYAN}Size: ${BOLD}${formatted_size}${NC}$(printf "%$((58 - ${#formatted_size}))s")${MAGENTA}║${NC}"
            printf "${BOLD}${MAGENTA}║${NC}  ${DIM}%-65s${MAGENTA}║${NC}\n" "$inst_line"

            local disp_desc="$description"
            if [ ${#disp_desc} -gt 65 ]; then
                disp_desc="${disp_desc:0:62}..."
            fi
            printf "${BOLD}${MAGENTA}║${NC}  ${DIM}%-65s${MAGENTA}║${NC}\n" "$disp_desc"
            echo -e "${BOLD}${MAGENTA}╚════════════════════════════════════════════════════════════════════════╝${NC}"

            # Interactive prompt
            while true; do
                echo -e "\n  ${YELLOW}❓ What to do with this package?${NC}"
                local prev_hint=""
                { [ $bi -gt 0 ] || [ $came_from -gt 0 ]; } && prev_hint="  |  ${YELLOW}${BOLD}[p]${NC} Previous"
                echo -e "     ${RED}${BOLD}[d]${NC} Delete  |  ${GREEN}${BOLD}[k]${NC} Keep  |  ${BLUE}${BOLD}[i]${NC} Info${prev_hint}  |  ${CYAN}${BOLD}[s]${NC} Skip batch  |  ${MAGENTA}${BOLD}[q]${NC} Quit"
                echo -en "  ${BOLD}➤${NC} "

                read -r response < /dev/tty

                case "$response" in
                    [Dd]|[Dd][Ee][Ll]|[Dd][Ee][Ll][Ee][Tt][Ee])
                        PACKAGES_TO_REMOVE+=("$package")
                        echo -e "\n  ${RED}${BOLD}🗑️  MARKED FOR DELETION${NC}"
                        sleep 0.5
                        bi=$((bi + 1))
                        break
                        ;;
                    [Kk]|[Kk][Ee][Ee][Pp]|"")
                        echo -e "\n  ${GREEN}${BOLD}✓ KEEPING PACKAGE${NC}"
                        sleep 0.5
                        bi=$((bi + 1))
                        break
                        ;;
                    [Ii]|[Ii][Nn][Ff][Oo])
                        show_package_detail "$package"
                        continue
                        ;;
                    [Pp]|[Pp][Rr][Ee][Vv])
                        if [ $bi -gt 0 ]; then
                            echo -e "\n  ${YELLOW}${BOLD}⬅  Going back to previous package...${NC}"
                            sleep 0.4
                            bi=$((bi - 1))
                            break
                        elif [ $came_from -gt 0 ]; then
                            echo -e "\n  ${YELLOW}${BOLD}⬅  Going back to package #${came_from}...${NC}"
                            sleep 0.4
                            jump_to=$came_from
                            came_from=0
                            bi=${#batch_packages[@]}
                            break
                        else
                            echo -e "  ${DIM}Already at the first package.${NC}"
                            continue
                        fi
                        ;;
                    [Ss]|[Ss][Kk][Ii][Pp])
                        echo -e "\n  ${BLUE}${BOLD}⏭  Skipping to next batch...${NC}"
                        sleep 0.8
                        skip_batch=true
                        bi=${#batch_packages[@]}  # exit batch loop
                        break
                        ;;
                    [Qq]|[Qq][Uu][Ii][Tt])
                        echo -e "\n  ${MAGENTA}${BOLD}👋 Ending review early...${NC}"
                        sleep 0.5
                        continue_review=false
                        bi=${#batch_packages[@]}  # exit batch loop
                        break
                        ;;
                    ''|*[!0-9]*)
                        echo -e "  ${RED}❌ Invalid choice. Please enter: d, k, i, p, s, or q (or a number to jump)${NC}"
                        continue
                        ;;
                    *)
                        # Numeric jump
                        local target=$response
                        if [ "$target" -ge 1 ] && [ "$target" -le "$MAX_PACKAGES" ] 2>/dev/null; then
                            echo -e "\n  ${CYAN}${BOLD}↪  Jumping to package #${target}...${NC}"
                            sleep 0.4
                            came_from=$lineno   # remember where we jumped from
                            jump_to=$target
                            bi=${#batch_packages[@]}  # exit inner loop
                        else
                            echo -e "  ${RED}❌ Package number must be between 1 and ${MAX_PACKAGES}${NC}"
                            continue
                        fi
                        break
                        ;;
                esac
            done

            if [ "$continue_review" = false ]; then break; fi

            if [ $bi -lt ${#batch_packages[@]} ] && [ "$skip_batch" = false ]; then
                echo -e "\n${DIM}$(printf '─%.0s' {1..77})${NC}\n"
            fi
        done
        
        # Check if we should continue
        if [ $continue_review = false ]; then
            break
        fi

        # Handle jump-to-number
        if [ $jump_to -gt 0 ]; then
            start_index=$jump_to
            jump_to=0
            # came_from is preserved (declared outside loop)
            continue
        fi
        came_from=0   # reset when advancing to next batch normally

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
    echo -e "  ${BOLD}•${NC} Review packages sorted by size or install date"
    echo -e "  ${BOLD}•${NC} View detailed package information"
    echo -e "  ${BOLD}•${NC} Mark packages for ${RED}${BOLD}deletion${NC} or ${GREEN}${BOLD}keep${NC} them"
    echo -e "  ${BOLD}•${NC} Skip batches or quit anytime with ${CYAN}${BOLD}[s]${NC} or ${MAGENTA}${BOLD}[q]${NC}"
    echo -e "  ${BOLD}•${NC} Safe removal with confirmation\n"

    # Sort mode selection
    select_sort_mode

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
