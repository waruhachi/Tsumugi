#pragma once

#import <UIKit/UIKit.h>

// For the two programs behind a website on the Home Screen. iOS starts them in the background when the website gets a message, and can pause them again before they have read it.
void TsumugiWaitForMessages(void);
