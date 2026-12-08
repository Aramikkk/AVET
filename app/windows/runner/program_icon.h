#ifndef RUNNER_PROGRAM_ICON_H_
#define RUNNER_PROGRAM_ICON_H_

#include <cstdint>
#include <string>
#include <vector>

// A program's icon as pixels: blue, green, red, alpha (the colours already
// multiplied by the alpha), rows from the top.
struct ProgramIcon {
  int width = 0;
  int height = 0;
  std::vector<uint8_t> pixels;
};

// The icon of the program at |path| (UTF-8); empty when it has none.
ProgramIcon ReadProgramIcon(const std::string& path);

#endif  // RUNNER_PROGRAM_ICON_H_
