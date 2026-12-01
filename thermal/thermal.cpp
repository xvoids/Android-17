#include <android/hardware/thermal/1.0/IThermal.h>
#include <hidl/HidlTransportSupport.h>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <dirent.h>
#include <unistd.h>
#include <vector>

using namespace android::hardware::thermal::V1_0;
using android::hardware::Return;
using android::hardware::Void;
static bool readWord(const std::string& path, char (&word)[80]) {
    FILE* file = fopen(path.c_str(), "r");
    if (!file) return false;
    bool ok = fscanf(file, "%79s", word) == 1;
    fclose(file);
    return ok;
}
static float celsius(const std::string& path) {
    char text[80];
    if (!readWord(path, text)) return NAN;
    char* end;
    long milli = strtol(text, &end, 10);
    return *end ? NAN : milli / 1000.f;
}
class K518Thermal final : public IThermal {
public:
    Return<void> getTemperatures(getTemperatures_cb reply) override {
        std::vector<Temperature> result;
        DIR* zones = opendir("/sys/class/thermal");
        if (zones) {
            while (auto entry = readdir(zones)) {
                if (strncmp(entry->d_name, "thermal_zone", 12)) continue;
                std::string zone = std::string("/sys/class/thermal/") + entry->d_name + "/";
                char name[80];
                if (!readWord(zone + "type", name)) continue;
                Temperature sensor{};
                if (!strcmp(name, "soc-thermal")) sensor.type = TemperatureType::CPU;
                else if (!strcmp(name, "gpu-thermal")) sensor.type = TemperatureType::GPU;
                else continue;
                sensor.name = name;
                sensor.currentValue = celsius(zone + "temp");
                sensor.throttlingThreshold = sensor.shutdownThreshold = sensor.vrThrottlingThreshold = NAN;
                for (int i = 0; i < 32; ++i) {
                    std::string trip = zone + "trip_point_" + std::to_string(i);
                    char kind[80];
                    if (!readWord(trip + "_type", kind)) break;
                    float value = celsius(trip + "_temp");
                    if (!strcmp(kind,"passive")) sensor.throttlingThreshold = std::fmin(sensor.throttlingThreshold,value);
                    if (!strcmp(kind,"critical")) sensor.shutdownThreshold = std::fmin(sensor.shutdownThreshold,value);
                }
                result.push_back(sensor);
            }
            closedir(zones);
        }
        ThermalStatus status{};
        if (result.empty()) { status.code = ThermalStatusCode::FAILURE; status.debugMessage = "thermal zones unavailable"; }
        reply(status, result);
        return Void();
    }
    Return<void> getCoolingDevices(getCoolingDevices_cb reply) override {
        reply({}, {}); // K518 has no fan tachometer.
        return Void();
    }
    Return<void> getCpuUsages(getCpuUsages_cb reply) override {
        std::vector<CpuUsage> result;
        long hz = sysconf(_SC_CLK_TCK);
        FILE* file = fopen("/proc/stat","r");
        if (file && hz > 0) {
            char line[512];
            while (fgets(line,sizeof(line),file)) {
                unsigned cpu; unsigned long long user,nice,sys,idle,wait,irq,soft,steal;
                if (sscanf(line,"cpu%u %llu %llu %llu %llu %llu %llu %llu %llu",&cpu,&user,&nice,&sys,&idle,&wait,&irq,&soft,&steal)!=9) continue;
                CpuUsage item{};
                item.name = "cpu" + std::to_string(cpu);
                auto active = user+nice+sys+irq+soft+steal;
                item.active = active*1000/hz;
                item.total = (active+idle+wait)*1000/hz;
                item.isOnline = true;
                result.push_back(item);
            }
        }
        if (file) fclose(file);
        ThermalStatus status{};
        if (result.empty()) status.code = ThermalStatusCode::FAILURE;
        reply(status,result);
        return Void();
    }
};
int main() {
    android::hardware::configureRpcThreadpool(1, true);
    auto* service = new K518Thermal;
    service->incStrong(service);
    if (service->registerAsService() != android::OK) return 1;
    android::hardware::joinRpcThreadpool();
    return 1;
}
