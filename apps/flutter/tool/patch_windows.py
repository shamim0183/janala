"""Run in CI after `flutter create --platforms windows`: the window and the .exe say "Janala Next",
a comfortable first size, and the NEXT icon (tool/windows/app_icon.ico)."""
import pathlib, re, shutil

app = pathlib.Path(__file__).resolve().parent.parent
win = app / 'windows'

cm = win / 'CMakeLists.txt'
s = cm.read_text()
s = re.sub(r'set\(BINARY_NAME "[^"]+"\)', 'set(BINARY_NAME "JanalaNext")', s)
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
