from sklearn.datasets import load_digits
from sklearn.model_selection import train_test_split
from sklearn.neural_network import MLPClassifier
import numpy as np

digits = load_digits()
X = digits.data
y = digits.target

X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=0.2, random_state=0)

net = MLPClassifier(hidden_layer_sizes=(16,), activation="relu", max_iter=1000, random_state=0)
net.fit(X_train, y_train)

print("train accuracy:", net.score(X_train, y_train))
print("test accuracy:", net.score(X_test, y_test))

W1, W2 = net.coefs_
b1, b2 = net.intercepts_

s1 = 127 / np.max(np.abs(W1))
W1q = np.round(W1 * s1).astype(np.int32)
b1q = np.round(b1 * s1).astype(np.int32)

h_train = np.maximum(X_train.astype(np.int32) @ W1q + b1q, 0)
shift = max(0, int(np.ceil(np.log2(h_train.max() / 127))))

s2 = 127 / np.max(np.abs(W2))
W2q = np.round(W2 * s2).astype(np.int32)
b2q = np.round(b2 * s1 / 2**shift * s2).astype(np.int32)

def predict_int(X):
    h = np.maximum(X.astype(np.int32) @ W1q + b1q, 0)
    h = h >> shift
    out = h @ W2q + b2q
    return np.argmax(out, axis=1)

print("shift:", shift)
print("INT8 test accuracy:", np.mean(predict_int(X_test) == y_test))