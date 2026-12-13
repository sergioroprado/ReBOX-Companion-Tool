A PowerShell script (Windows) for downloading "files" compatible with the ReBLOX emulator for the PS Vita. 

ReBLOX uses MAME ROMs; however, the list of compatible games is somewhat limited, and many titles are not yet supported by ReBLOX. If you already possess the complete MAME ROMset, this script will be of no use to you. But if you only want to download the ROMs compatible with ReBLOX—and wish to avoid the time-consuming process of downloading and filtering the entire ROMset (137 GB of ROMs plus 937 GB of CHDs)—this script is incredibly helpful. 

Features of this script include: 

Automatically searching for and downloading games based on: 

- Manufacturer (Capcom, Sega, etc.)

- Board Type (CPS2, NeoGeo, etc.)

- Category (Fighting, Racing, etc.)

- Download the complete list of ReBLOX-compatible games while filtering out all incompatible ones

- Downloading "video snaps" (previews) for the selected games. 


<img width="546" height="339" alt="image" src="https://github.com/user-attachments/assets/be23ebad-c16b-4d40-bcdc-fb6e69402c9f" />




How it works:

The script reads the database of rebox.dat and rebox_romlist.json, and search/download from know places the roms, chds and video snaps it finds. Get both files from here: https://github.com/Reyanon/ReBOX/releases. It also use the catver.ini database to list the Categories list you can choose to download. Get this file here: https://www.progettosnaps.net/download/?tipo=catver&file=pS_CatVer_289.zip

When a new ReBOX update expands the game compatibility, you need to get the new rebox.dat and rebox_romlist.json and run the script again to download the new games added to the compatility list.




What you need:

Download either `Rebox-Companion-Tool.ps1` or `Rebox-Companion-Tool-Eng.ps1`. 

Download rebox.dat and rebox_romlist.json (https://github.com/Reyanon/ReBOX/releases.)

Download pS_CatVer_289.zip and get the file catver.ini (https://www.progettosnaps.net/download/?tipo=catver&file=pS_CatVer_289.zip)

Put all files on the same folder

Right-click the file and select "Run with PowerShell." 

The script will open a window. Choose what you want.


The downloaded files will be saved in a `rebox` subdirectory within the same folder where you placed the script. 

Copy the `roms` and `video` folders to the `data/rebox` directory on your PS Vita.


KNOWN ISSUES:
The script may fail to find some ROMs / CHDs / video snaps.
