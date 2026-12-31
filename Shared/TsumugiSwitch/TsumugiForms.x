#import "TsumugiForms.h"

%group TsumugiForms

// Safari names the classes of its form objects here. Later versions of WebKit ignore them.
%hook _WKProcessPoolConfiguration

- (void)setCustomClassesForParameterCoder:(NSSet<Class> *)classes {
	%orig;
	TsumugiAllowFormClasses(classes);
}

%end

%hook WKWebProcessPlugInBrowserContextController

%property (nonatomic, strong) TsumugiFormDelegate *tsumugiFormDelegate;

- (void)_setFormDelegate:(id)formDelegate {
	TsumugiFormDelegate *delegate = [TsumugiFormDelegate delegateWithTarget:formDelegate];
	%orig(delegate);
	[(WKWebProcessPlugInBrowserContextController *)self setTsumugiFormDelegate:delegate];
}

%end

%hook WKWebView

%property (nonatomic, strong) TsumugiFormDelegate *tsumugiInputDelegate;

- (void)_setInputDelegate:(id)inputDelegate {
	TsumugiFormDelegate *delegate = [TsumugiFormDelegate delegateWithTarget:inputDelegate];
	%orig(delegate);
	[(WKWebView *)self setTsumugiInputDelegate:delegate];
}

%end

%hook WKFocusedElementInfo

- (instancetype)initWithFocusedElementInformation:(const void *)information isUserInitiated:(BOOL)isUserInitiated userObject:(id)userObject {
	id formObject = TsumugiUnpackFormObject(userObject);
	return %orig(information, isUserInitiated, formObject);
}

%end

%end

void TsumugiKeepFormObjects(void) {
	if (@available(iOS 17, *)) return;

	Class poolConfiguration = TsumugiCurrentClass(%c(_WKProcessPoolConfiguration));
	Class page = TsumugiCurrentClass(%c(WKWebProcessPlugInBrowserContextController));
	Class webView = TsumugiCurrentClass(%c(WKWebView));
	Class focusedElement = TsumugiCurrentClass(%c(WKFocusedElementInfo));
	if (!poolConfiguration || !page || !webView || !focusedElement) return;

	%init(TsumugiForms, _WKProcessPoolConfiguration = poolConfiguration, WKWebProcessPlugInBrowserContextController = page, WKWebView = webView, WKFocusedElementInfo = focusedElement);
}
