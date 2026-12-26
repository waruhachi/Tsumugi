#import "TsumugiKeys.h"

int TsumugiCurve25519(uint8_t *output, const uint8_t *secretKey, const uint8_t *base) {
	uint8_t result[TsumugiKeyLength] = {0};
	cccurve25519(result, secretKey, base);

	uint8_t bits = 0;
	for (size_t index = 0; index < sizeof result; index++) bits |= result[index];

	memcpy(output, result, sizeof result);
	memset_s(result, sizeof result, 0, sizeof result);

	return bits ? 0 : -1;
}

int TsumugiMakeCurve25519PublicKey(uint8_t *publicKey, const uint8_t *secretKey) {
	static const uint8_t base[TsumugiKeyLength] = {9};
	return TsumugiCurve25519(publicKey, secretKey, base);
}

int TsumugiMakeCurve25519KeyPair(void *random, uint8_t *publicKey, uint8_t *secretKey) {
	arc4random_buf(secretKey, TsumugiKeyLength);
	secretKey[0] &= 248;
	secretKey[31] = (secretKey[31] & 127) | 64;

	return TsumugiMakeCurve25519PublicKey(publicKey, secretKey);
}

int TsumugiMakeEd25519KeyPair(const void *digest, void *random, uint8_t *publicKey, uint8_t *secretKey) {
	uint8_t expected[TsumugiKeyLength];
	cced25519_make_key_pair(digest, random, publicKey, secretKey);

	return cced25519_make_pub(digest, expected, secretKey) || memcmp(expected, publicKey, sizeof expected) ? -1 : 0;
}

int TsumugiSignEd25519(const void *digest, uint8_t *signature, size_t length, const void *message, const uint8_t *publicKey, const uint8_t *secretKey) {
	memset(signature, 0, TsumugiSignatureLength);
	cced25519_sign(digest, signature, length, message, publicKey, secretKey);

	return cced25519_verify(digest, length, message, signature, publicKey);
}
