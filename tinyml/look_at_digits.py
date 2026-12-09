from sklearn.datasets import load_digits
import matplotlib.pyplot as plt 

digits = load_digits()

print("number of images:", len(digits.images))
print("shape of one image:", digits.images[0].shape)
print("first image as numbers:")
print(digits.images[0])
print("its label:", digits.target[0])

fig, axes = plt.subplots(1, 10, figsize=(10, 2))
for i in range(10):
    axes[i].imshow(digits.images[i], cmap="gray_r")
    axes[i].set_title(digits.target[i])
    axes[i].axis("off")
plt.savefig("tinyml/digits.png")
print("saved tinyml/digits.png")