#include <random>
#include <vector>
#include <fstream>
#include <iterator>
#include <filesystem>
#include <cstdint>
#include <iostream>
extern "C" int LLVMFuzzerTestOneInput(const std::uint8_t*, std::size_t);
int main(){
 std::mt19937 rng(12345); std::vector<std::vector<std::uint8_t>> seeds;
 for (auto &p: std::filesystem::directory_iterator("fuzz/seeds")) {
   std::ifstream f(p.path(),std::ios::binary);
   seeds.emplace_back(std::istreambuf_iterator<char>(f),std::istreambuf_iterator<char>());
   LLVMFuzzerTestOneInput(seeds.back().data(),seeds.back().size());
 }
 for(int i=0;i<100000;i++) {
   auto v=seeds[rng()%seeds.size()];
   if (i%10==0) { v.resize(rng()%4097); for(auto &b:v) b=rng()%256; }
   else for(unsigned n=1+rng()%8;n--;){
     auto pos=rng()%(v.size()+1);
     if(pos==v.size() || rng()%3==0) v.insert(v.begin()+pos,rng()%256);
     else if(rng()%2) v[pos]=rng()%256;
     else v.erase(v.begin()+pos);
   }
   LLVMFuzzerTestOneInput(v.data(),v.size());
 }
 std::cout << "100000 mutated inputs + " << seeds.size() << " seeds OK\n";
}
