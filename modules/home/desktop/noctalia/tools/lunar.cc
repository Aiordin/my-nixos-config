// lunar-info —— 公历 → 农历（用 ICU 的 Chinese 历法，不自己维护农历表）
//
// 用法：每行一个公历日期 YYYY-MM-DD（stdin），输出：
//   YYYY-MM-DD <农历年> <月> <日> <闰月 0|1>
//
// ICU4C 没有 ChineseCalendar 的 C++ 头，只能走 ucal_* C 接口，
// 用 locale "zh_CN@calendar=chinese" 打开中国历法。
//
// 农历年取 UCAL_EXTENDED_YEAR（公历年 + 2637 左右），脚本里再减回去。
// 时区固定 Asia/Shanghai：农历日界与节气都以北京时间为准。
#include <unicode/ucal.h>
#include <unicode/ustring.h>
#include <unicode/utypes.h>

#include <cstdio>
#include <cstring>
#include <iostream>
#include <string>

int main()
{
    UErrorCode status = U_ZERO_ERROR;
    UChar tzId[16];
    int32_t tzLen = 0;
    u_strFromUTF8(tzId, 16, &tzLen, "Asia/Shanghai", -1, &status);
    if (U_FAILURE(status)) {
        std::cerr << "lunar-info: timezone id conversion failed\n";
        return 1;
    }

    // 公历：用来把 YYYY-MM-DD 变成毫秒时间戳
    UCalendar *greg = ucal_open(tzId, tzLen, "zh_CN", UCAL_GREGORIAN, &status);
    // 农历
    UCalendar *chin = ucal_open(tzId, tzLen, "zh_CN@calendar=chinese", UCAL_DEFAULT, &status);
    if (U_FAILURE(status) || !greg || !chin) {
        std::cerr << "lunar-info: calendar open failed: " << u_errorName(status) << "\n";
        return 1;
    }

    std::string line;
    while (std::getline(std::cin, line)) {
        if (line.empty())
            continue;

        int y = 0, m = 0, d = 0;
        if (std::sscanf(line.c_str(), "%d-%d-%d", &y, &m, &d) != 3) {
            std::cout << line << " error\n";
            continue;
        }

        status = U_ZERO_ERROR;
        ucal_clear(greg);
        ucal_set(greg, UCAL_YEAR, y);
        ucal_set(greg, UCAL_MONTH, m - 1);
        ucal_set(greg, UCAL_DATE, d);
        UDate t = ucal_getMillis(greg, &status);
        if (U_FAILURE(status)) {
            std::cout << line << " error\n";
            continue;
        }

        status = U_ZERO_ERROR;
        ucal_setMillis(chin, t, &status);
        int32_t ey = ucal_get(chin, UCAL_EXTENDED_YEAR, &status);
        int32_t mon = ucal_get(chin, UCAL_MONTH, &status) + 1;
        int32_t day = ucal_get(chin, UCAL_DATE, &status);
        int32_t leap = ucal_get(chin, UCAL_IS_LEAP_MONTH, &status);
        if (U_FAILURE(status)) {
            std::cout << line << " error\n";
            continue;
        }

        std::cout << line << ' ' << ey << ' ' << mon << ' ' << day << ' ' << leap << "\n";
    }

    ucal_close(greg);
    ucal_close(chin);
    return std::cout ? 0 : 1;
}
