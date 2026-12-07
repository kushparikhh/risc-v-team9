from train import W1q, b1q, W2q, b2q, X_test, y_test

data = []

for w in W1q.T.flatten():
    data.append(int(w) & 0xFF)

for b in b1q:
    b = int(b) & 0xFFFFFFFF
    data += [b & 0xFF, (b >> 8) & 0xFF, (b >> 16) & 0xFF, b >> 24]

for w in W2q.T.flatten():
    data.append(int(w) & 0xFF)

for b in b2q:
    b = int(b) & 0xFFFFFFFF
    data += [b & 0xFF, (b >> 8) & 0xFF, (b >> 16) & 0xFF, b >> 24]

for p in X_test[:10].flatten():
    data.append(int(p))

for label in y_test[:10]:
    data.append(int(label))

f = open("tinyml/tinyml.mem", "w")
for i in range(len(data)):
    f.write("%02X " % data[i])
    if i % 16 == 15:
        f.write("\n")
f.write("\n")
f.close()

print("bytes:", len(data))
print("labels:", y_test[:10])