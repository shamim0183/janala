"""Run in CI after `flutter create --platforms windows`: the window and the .exe say "Janala Next",
a comfortable first size, and the NEXT icon (tool/windows/app_icon.ico)."""
import pathlib, re, shutil

app = pathlib.Path(__file__).resolve().parent.parent
win = app / 'windows'

cm = win / 'CMakeLists.txt'
s = cm.read_text()
s = re.sub(r'set\(BINARY_NAME "[^"]+"\)', 'set(BINARY_NAME "JanalaNext")', s)
# Bundle matching Visual C++ Runtime DLLs (msvcp140*.dll, vcruntime140*.dll, concrt140.dll) next to
# JanalaNext.exe. GitHub Actions builds on win25-vs2026 (MSVC 14.4x+): PCs without the latest VC++
# Redistributable (or with an older System32 msvcp140.dll) fail to launch or crash on std::mutex
# before any window opens. App-local CRT DLLs in the exe folder fix this for every Windows 10/11 PC.
if 'InstallRequiredSystemLibraries' not in s:
    s += (
        '\n# Bundle Visual C++ runtime DLLs next to JanalaNext.exe (zero-install portable PC run)\n'
        'set(CMAKE_INSTALL_SYSTEM_RUNTIME_LIBS_SKIP TRUE)\n'
        'include(InstallRequiredSystemLibraries)\n'
        'if(CMAKE_INSTALL_SYSTEM_RUNTIME_LIBS)\n'
        '  install(FILES ${CMAKE_INSTALL_SYSTEM_RUNTIME_LIBS}\n'
        '    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"\n'
        '    COMPONENT Runtime)\n'
        'else()\n'
        '  get_filename_component(_msvc_dir "${CMAKE_CXX_COMPILER}" DIRECTORY)\n'
        '  get_filename_component(_msvc_vc "${_msvc_dir}/../../../../../.." ABSOLUTE)\n'
        '  file(GLOB _vc_crt_dlls\n'
        '    "${_msvc_vc}/Redist/MSVC/*/x64/Microsoft.VC*.CRT/msvcp140*.dll"\n'
        '    "${_msvc_vc}/Redist/MSVC/*/x64/Microsoft.VC*.CRT/vcruntime140*.dll"\n'
        '    "${_msvc_vc}/Redist/MSVC/*/x64/Microsoft.VC*.CRT/concrt140.dll"\n'
        '  )\n'
        '  if(_vc_crt_dlls)\n'
        '    install(FILES ${_vc_crt_dlls}\n'
        '      DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"\n'
        '      COMPONENT Runtime)\n'
        '  endif()\n'
        'endif()\n'
    )
cm.write_text(s)

main = win / 'runner/main.cpp'
s = main.read_text()
s = s.replace('L"janala_next"', 'L"Janala Next"')
s = re.sub(r'Win32Window::Size size\(\d+, \d+\);', 'Win32Window::Size size(1280, 760);', s)
main.write_text(s)

rc = win / 'runner/Runner.rc'
s = rc.read_text()
s = s.replace('"janala_next"', '"Janala Next"').replace('"janala_next.exe"', '"JanalaNext.exe"')
s = re.sub(r'VALUE "CompanyName", "[^"]*"', 'VALUE "CompanyName", "Janala"', s)
s = re.sub(r'VALUE "FileDescription", "[^"]*"', 'VALUE "FileDescription", "Janala Next"', s)
s = re.sub(r'VALUE "OriginalFilename", "[^"]*"', 'VALUE "OriginalFilename", "JanalaNext.exe"', s)
rc.write_text(s)

shutil.copy(app / 'tool/windows/app_icon.ico', win / 'runner/resources/app_icon.ico')
print(main.read_text()[:1200])
