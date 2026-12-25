#pragma once

#import <Foundation/Foundation.h>
#import <stdio.h>
#import <stdlib.h>
#import <sys/stat.h>
#import <unistd.h>

#import "../Settings/TsumugiFolder.h"

extern int proc_pidpath(int pid, void *buffer, uint32_t size);
