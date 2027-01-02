# Some of iOS's classes can't be sent any message, not even retain, so ARC must stay out of the files that handle every class.
$(TSUMUGI_SWITCH)/TsumugiBlocks.x_CFLAGS = -fno-objc-arc
$(TSUMUGI_SWITCH)/TsumugiClasses.m_CFLAGS = -fno-objc-arc
$(TSUMUGI_SWITCH)/TsumugiFirstUse.m_CFLAGS = -fno-objc-arc
$(TSUMUGI_SWITCH)/TsumugiHooks.m_CFLAGS = -fno-objc-arc
$(TSUMUGI_SWITCH)/TsumugiSwitch.x_CFLAGS = -fno-objc-arc
