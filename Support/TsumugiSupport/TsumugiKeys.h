#pragma once

#import <Foundation/Foundation.h>

#import "TsumugiReplacements.h"

enum { TsumugiKeyLength = 32,
	TsumugiSignatureLength = 64 };

// Before iOS 17 the first three return nothing, and WebKit takes whatever is left in the register for an error.
extern void cccurve25519(uint8_t *output, const uint8_t *secretKey, const uint8_t *base);
extern void cced25519_make_key_pair(const void *digest, void *random, uint8_t *publicKey, uint8_t *secretKey);
extern void cced25519_sign(const void *digest, uint8_t *signature, size_t length, const void *message, const uint8_t *publicKey, const uint8_t *secretKey);
extern int cced25519_make_pub(const void *digest, uint8_t *publicKey, const uint8_t *secretKey);
extern int cced25519_verify(const void *digest, size_t length, const void *message, const uint8_t *signature, const uint8_t *publicKey);

TSUMUGI_EXPORT int TsumugiCurve25519(uint8_t *output, const uint8_t *secretKey, const uint8_t *base);
TSUMUGI_EXPORT int TsumugiMakeCurve25519PublicKey(uint8_t *publicKey, const uint8_t *secretKey);
TSUMUGI_EXPORT int TsumugiMakeCurve25519KeyPair(void *random, uint8_t *publicKey, uint8_t *secretKey);

// These check their own result, so a failure is still seen where the system doesn't report one.
TSUMUGI_EXPORT int TsumugiMakeEd25519KeyPair(const void *digest, void *random, uint8_t *publicKey, uint8_t *secretKey);
TSUMUGI_EXPORT int TsumugiSignEd25519(const void *digest, uint8_t *signature, size_t length, const void *message, const uint8_t *publicKey, const uint8_t *secretKey);
