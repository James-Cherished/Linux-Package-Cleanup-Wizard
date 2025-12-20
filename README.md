# 🧙‍♂️ Interactive Package Cleanup Wizard🧙‍♂️


CLI tool that helps you find and remove heavy system bloat without breaking your OS. It scans your packages, sorts them by size, and guides you through a batch review process with a nice terminal UI.

## ✨ Features

- **📊 Size-Sorted Scan:** Instantly identifies the heaviest packages eating your disk space.
    
- **🎮 Interactive Review:** Review packages in digestible batches of 10—no wall of text.
    
- **🛡️ Foolproof:** Nothing is deleted until you type `DELETE` in the final confirmation step.
    
- **⏭️ Smart Navigation:** Keep, Delete, Info, Skip Batch, or Quit anytime.
    
- **🎨 Beautiful UI:** Spinners, progress bars, and color-coded status indicators.
    
- **📝 Auto-Logging:** Automatically saves `packages-by-size.txt` and removal logs to your current directory.
    

## 🚀  Quick Start

## 🧹 One-Line Run  ✨

Run the wizard directly without installing anything:

wget -qO- https://raw.githubusercontent.com/James-Cherished/Linux-Package-Cleanup-Wizard/main/package-cleanup-wizard.sh | bash




## 🎮 How to Use

1. **Scan:** The wizard scans your system (using `dpkg-query`) to find installed packages.
    
2. **Review:** You'll see your top 300 heaviest packages. For each one, choose an action:
    
    - `[d]` **Delete:** Mark for removal.
        
    - `[k]` **Keep:** Ignore and move to next.
        
    - `[i]` **Info:** Show full package description.
        
    - `[s]` **Skip:** Jump to the next batch of 10.
        
    - `[q]` **Quit:** Stop reviewing and go to removal summary.
        
3. **Confirm:** Review your "Kill List" and confirm deletion.
    
4. **Cleanup:** The script runs `apt purge` and automatically handles `autoremove` to clean dependencies.
    

## 🖼️ Screenshots

![alt text](image.png)

## ⚠️ Disclaimer

Always read what you are deleting.** Don't delete system packages (like `systemd`, `bash`, or desktop environments) unless you know exactly what you are doing.
I am not responsible for anything that goes wrong.

## 🤝 Contributing

Found a bug? Want to contribute? PRs are welcome!
