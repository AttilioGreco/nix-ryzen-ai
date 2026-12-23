#include <cmath>
#include <iomanip>
#include <iostream>
#include <onnxruntime_cxx_api.h>
#include <vector>
int main(int argc, char **argv) try {
  Ort::Env env(ORT_LOGGING_LEVEL_WARNING, "probe");
  Ort::SessionOptions opt;
  opt.AppendExecutionProvider_VitisAI();
  opt.EnableProfiling("profile");
  Ort::SessionOptions cpuopt;
  Ort::Session cpu(env, argv[1], cpuopt);
  if (cpu.GetInputCount() > 1) {
    // E5 exports symbolic axes. Compile for the same shape as the probe.
    opt.AddFreeDimensionOverrideByName("batch_size", 1);
    opt.AddFreeDimensionOverrideByName("sequence_length", 256);
  }
  Ort::Session session(env, argv[1], opt);
  auto mem = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
  Ort::AllocatorWithDefaultOptions allocator;
  auto inputs = session.GetInputNames(), outputs = session.GetOutputNames();
  std::vector<const char *> names;
  std::vector<Ort::Value> tensors;
  std::vector<int64_t> ids(256, 1), zeros(256);
  std::vector<float> img(3072, .3f);
  for (int i = 0; i < 256; ++i)
    ids[i] = i + 4;
  for (auto &name : inputs) {
    names.push_back(name.c_str());
    if (name == "attention_mask") {
      static std::vector<int64_t> mask(256, 1);
      int64_t dims[] = {1, 256};
      tensors.emplace_back(
          Ort::Value::CreateTensor<int64_t>(mem, mask.data(), 256, dims, 2));
      continue;
    }
    if (name == "input") {
      int64_t shape[] = {1, 3, 32, 32};
      tensors.emplace_back(Ort::Value::CreateTensor<float>(
          mem, img.data(), img.size(), shape, 4));
    } else {
      int64_t shape[] = {1, 256};
      tensors.emplace_back(Ort::Value::CreateTensor<int64_t>(
          mem, name == "token_type_ids" ? zeros.data() : ids.data(), 256, shape,
          2));
    }
  }
  const char *output = outputs[0].c_str();
  auto ref = cpu.Run(Ort::RunOptions{nullptr}, names.data(), tensors.data(),
                     names.size(), &output, 1);
  for (int i = 0; i < 3; i++) {
    auto result = session.Run(Ort::RunOptions{nullptr}, names.data(),
                              tensors.data(), names.size(), &output, 1);
    auto n = result[0].GetTensorTypeAndShapeInfo().GetElementCount();
    if (n != ref[0].GetTensorTypeAndShapeInfo().GetElementCount())
      return 3;
    auto a = result[0].GetTensorData<float>();
    auto b = ref[0].GetTensorData<float>();
    double ab = 0, aa = 0, bb = 0;
    for (size_t j = 0; j < n; ++j) {
      ab += a[j] * b[j];
      aa += a[j] * a[j];
      bb += b[j] * b[j];
    }
    double cosine = ab / std::sqrt(aa * bb);
    std::cout << "values=" << n << " cosine=" << std::setprecision(9) << cosine
              << std::endl;
    if (!std::isfinite(cosine) || cosine < 0.99)
      return 3;
  }
  auto file = session.EndProfilingAllocated(allocator);
  std::cout << file.get() << std::endl;
} catch (std::exception &e) {
  std::cerr << e.what() << std::endl;
  return 1;
}
