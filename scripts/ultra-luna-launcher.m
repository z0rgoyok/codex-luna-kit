#import <Foundation/Foundation.h>

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static NSString *environmentValue(NSDictionary *environment, NSString *key) {
    id value = environment[key];
    return [value isKindOfClass:[NSString class]] && [value length] > 0 ? value : nil;
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSBundle *bundle = [NSBundle mainBundle];
        NSDictionary *environment = [bundle objectForInfoDictionaryKey:@"LSEnvironment"];
        if (![environment isKindOfClass:[NSDictionary class]]) {
            fprintf(stderr, "Ultra Luna launcher: LSEnvironment is missing\n");
            return 78;
        }

        NSArray<NSString *> *environmentKeys = @[
            @"CODEX_HOME",
            @"CODEX_AUTH_HOME",
            @"CODEX_ELECTRON_USER_DATA_PATH",
        ];
        for (NSString *key in environmentKeys) {
            NSString *value = environmentValue(environment, key);
            if (value == nil) {
                fprintf(stderr, "Ultra Luna launcher: required %s is missing\n", key.UTF8String);
                return 78;
            }
            if (setenv(key.UTF8String, value.fileSystemRepresentation, 1) != 0) {
                fprintf(stderr, "Ultra Luna launcher: failed to set %s: %s\n", key.UTF8String, strerror(errno));
                return 71;
            }
        }

        NSString *userDataPath = environmentValue(environment, @"CODEX_ELECTRON_USER_DATA_PATH");
        NSString *realExecutable = [[bundle bundlePath]
            stringByAppendingPathComponent:@"Contents/MacOS/ChatGPT.real"];
        if (![[NSFileManager defaultManager] isExecutableFileAtPath:realExecutable]) {
            fprintf(stderr, "Ultra Luna launcher: real executable is missing: %s\n", realExecutable.fileSystemRepresentation);
            return 72;
        }

        char **childArguments = calloc((size_t)argc + 2, sizeof(char *));
        if (childArguments == NULL) {
            fprintf(stderr, "Ultra Luna launcher: argument allocation failed\n");
            return 71;
        }

        int childArgumentCount = 0;
        childArguments[childArgumentCount++] = strdup(argv[0]);
        for (int index = 1; index < argc; index++) {
            if (strncmp(argv[index], "--user-data-dir=", strlen("--user-data-dir=")) == 0) {
                continue;
            }
            childArguments[childArgumentCount++] = strdup(argv[index]);
        }

        NSString *userDataArgument = [@"--user-data-dir=" stringByAppendingString:userDataPath];
        childArguments[childArgumentCount++] = strdup(userDataArgument.fileSystemRepresentation);
        childArguments[childArgumentCount] = NULL;

        execv(realExecutable.fileSystemRepresentation, childArguments);
        fprintf(stderr, "Ultra Luna launcher: failed to exec ChatGPT.real: %s\n", strerror(errno));
        return 71;
    }
}
