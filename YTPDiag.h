// YTPDiag.h — diagnostic log for YTPlusRevanced.
//
// Off by default; the "Diagnostic log" switch in the tweak's settings (key diagnosticLog) turns
// it on. Open the feature in question, then SHAKE the device while the problem is on screen: the
// share sheet opens with the log, which is <app>/Documents/YTPlusDiag.log. Each line is also
// NSLog'd with the [YTPDIAG] tag. A line already logged is skipped.
//
// While the log is off, the macros below only test YTPDiagOn and don't evaluate their arguments.

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif
extern BOOL YTPDiagOn;
// Starts the log, or stops and deletes it
void YTPDiagSetEnabled(BOOL enabled);
void YTPDiagLog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
// Dump a view subtree (class / accessibilityLabel / accessibilityIdentifier / hidden).
// Used to discover Shorts button labels.
void YTPDiagDumpTree(id /* UIView * */ root, NSString *tag);
// Dump an ASDisplayNode/ELM yoga-node subtree (class / accessibilityIdentifier).
// Used to discover the new segmented like/dislike button node structure for RYD.
void YTPDiagDumpNodes(id /* ASDisplayNode * */ node, NSString *tag, int depth);
#ifdef __cplusplus
}
#endif
#define YTPDIAG(...)            do { if (YTPDiagOn) YTPDiagLog(__VA_ARGS__); } while (0)
#define YTPDIAG_TREE(root, tag) do { if (YTPDiagOn) YTPDiagDumpTree((root), (tag)); } while (0)
