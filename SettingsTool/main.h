#pragma once

#import <Foundation/Foundation.h>
#import <spawn.h>
#import <stdio.h>
#import <stdlib.h>
#import <sys/stat.h>
#import <sys/wait.h>
#import <unistd.h>

#import "../Shared/TsumugiSettings/TsumugiFolder.h"

extern int proc_pidpath(int pid, void *buffer, uint32_t size);
extern int posix_spawnattr_set_persona_np(const posix_spawnattr_t *attributes, uid_t persona, uint32_t flags);
extern int posix_spawnattr_set_persona_uid_np(const posix_spawnattr_t *attributes, uid_t user);
extern int posix_spawnattr_set_persona_gid_np(const posix_spawnattr_t *attributes, gid_t group);
