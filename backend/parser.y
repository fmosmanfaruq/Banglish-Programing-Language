%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

void yyerror(const char *s);
int yylex(void);

extern int keyword_count;
extern int line_number;

int identifier_count = 0;
char *identifiers[100];
int values[100];
int label_count = 0;
FILE *output_file;

// Flag to control execution during parsing
int should_execute = 1;
int condition_result = 0;

void add_identifier(char *id) {
    for(int i = 0; i < identifier_count; i++) {
        if(strcmp(identifiers[i], id) == 0) return;
    }
    identifiers[identifier_count] = strdup(id);
    values[identifier_count] = 0;
    identifier_count++;
}

int get_value(char *id) {
    for(int i = 0; i < identifier_count; i++) {
        if(strcmp(identifiers[i], id) == 0) return values[i];
    }
    return 0;
}

void set_value(char *id, int val) {
    for(int i = 0; i < identifier_count; i++) {
        if(strcmp(identifiers[i], id) == 0) {
            values[i] = val;
            return;
        }
    }
}

int get_label() {
    return label_count++;
}
%}

%union {
    int num;
    char *str;
}

%token DHORO LEKHO JODI JODI_NA HOITE
%token <str> IDENTIFIER
%token <num> NUMBER
%token GTE LTE EQ

%type <num> expression condition

%left '+' '-'
%left '*' '/'

%%

program:
       statement_list
       ;

statement_list:
              statement
              | statement_list statement
              ;

statement:
         declaration
         | print_statement
         | if_statement
         | for_loop
         ;

declaration:
           DHORO IDENTIFIER '=' expression ';' {
               if(should_execute) {
                   add_identifier($2);
                   set_value($2, $4);
               }
               fprintf(output_file, "    ; dhoro %s = %d\n", $2, $4);
               fprintf(output_file, "    mov dword [%s], %d\n", $2, $4);
               free($2);
           }
           ;

print_statement:
               LEKHO IDENTIFIER ';' {
                   if(should_execute) {
                       int val = get_value($2);
                       printf("%d\n", val);
                   }
                   fprintf(output_file, "    ; lekho %s\n", $2);
                   fprintf(output_file, "    mov eax, [%s]\n", $2);
                   fprintf(output_file, "    call print_num\n");
                   free($2);
               }
               | LEKHO expression ';' {
                   if(should_execute) {
                       printf("%d\n", $2);
                   }
                   fprintf(output_file, "    ; lekho %d\n", $2);
                   fprintf(output_file, "    mov eax, %d\n", $2);
                   fprintf(output_file, "    call print_num\n");
               }
               ;

condition:
         IDENTIFIER '>' expression {
             $$ = (get_value($1) > $3);
             free($1);
         }
         | IDENTIFIER '<' expression {
             $$ = (get_value($1) < $3);
             free($1);
         }
         | IDENTIFIER GTE expression {
             $$ = (get_value($1) >= $3);
             free($1);
         }
         | IDENTIFIER LTE expression {
             $$ = (get_value($1) <= $3);
             free($1);
         }
         | IDENTIFIER EQ expression {
             $$ = (get_value($1) == $3);
             free($1);
         }
         ;

if_statement:
            JODI '(' condition ')' {
                condition_result = $3;
                if(!condition_result) {
                    should_execute = 0;  // Disable execution for if-block
                }
            } '{' statement_list '}' {
                should_execute = 1;  // Re-enable execution
                fprintf(output_file, "    ; end if\n");
            }
            | JODI '(' condition ')' {
                condition_result = $3;
                if(!condition_result) {
                    should_execute = 0;  // Disable if-block
                }
            } '{' statement_list '}' {
                should_execute = 1;  // Re-enable before else
            } JODI_NA {
                if(condition_result) {
                    should_execute = 0;  // Disable else-block if condition was true
                }
            } '{' statement_list '}' {
                should_execute = 1;  // Re-enable execution
                fprintf(output_file, "    ; end if-else\n");
            }
            ;

for_loop:
        HOITE '(' DHORO IDENTIFIER '=' expression ';' IDENTIFIER '<' expression ';' IDENTIFIER '=' IDENTIFIER '+' expression ')' '{' statement_list '}' {
            add_identifier($4);
            
            int loop_start = get_label();
            int loop_end = get_label();
            
            fprintf(output_file, "    ; hoite loop\n");
            fprintf(output_file, "    mov dword [%s], %d\n", $4, $6);
            fprintf(output_file, "LOOP_START_%d:\n", loop_start);
            
            // Execute loop
            for(int i = $6; i < $10; i++) {
                set_value($4, i);
                // Loop body already executed during parsing
            }
            
            fprintf(output_file, "    mov eax, [%s]\n", $8);
            fprintf(output_file, "    cmp eax, %d\n", $10);
            fprintf(output_file, "    jge LOOP_END_%d\n", loop_end);
            fprintf(output_file, "    mov eax, [%s]\n", $14);
            fprintf(output_file, "    add eax, %d\n", $16);
            fprintf(output_file, "    mov [%s], eax\n", $12);
            fprintf(output_file, "    jmp LOOP_START_%d\n", loop_start);
            fprintf(output_file, "LOOP_END_%d:\n", loop_end);
            
            free($4);
            free($8);
            free($12);
            free($14);
        }
        ;

expression:
          NUMBER { 
              $$ = $1; 
          }
          | IDENTIFIER { 
              $$ = get_value($1);
              free($1);
          }
          | expression '+' expression { 
              $$ = $1 + $3; 
          }
          | expression '-' expression { 
              $$ = $1 - $3; 
          }
          | expression '*' expression { 
              $$ = $1 * $3; 
          }
          | expression '/' expression { 
              if($3 != 0) $$ = $1 / $3;
              else { printf("Error: Division by zero\n"); $$ = 0; }
          }
          | '(' expression ')' { 
              $$ = $2; 
          }
          ;

%%

void yyerror(const char *s) {
    fprintf(stderr, "Parse error at line %d: %s\n", line_number, s);
}

int main() {
    // Use a temporary file to capture all the code
    FILE *temp_file = tmpfile();
    if (!temp_file) {
        fprintf(stderr, "Error: Cannot create temp file\n");
        return 1;
    }
    
    output_file = temp_file;
    
    int result = yyparse();
    
    // Read all generated code from temp file
    fseek(temp_file, 0, SEEK_END);
    long code_size = ftell(temp_file);
    fseek(temp_file, 0, SEEK_SET);
    
    char *code_buffer = (char*)malloc(code_size + 1);
    if (code_buffer) {
        fread(code_buffer, 1, code_size, temp_file);
        code_buffer[code_size] = '\0';
    }
    fclose(temp_file);
    
    // Now write the final output file with proper structure
    output_file = fopen("output.asm", "w");
    if (!output_file) {
        fprintf(stderr, "Error: Cannot create output.asm\n");
        free(code_buffer);
        return 1;
    }
    
    // Data section
    fprintf(output_file, "section .data\n");
    fprintf(output_file, "    newline db 10, 0\n\n");
    
    // BSS section with all identifiers
    fprintf(output_file, "section .bss\n");
    fprintf(output_file, "    result resb 20\n");
    for(int i = 0; i < identifier_count; i++) {
        fprintf(output_file, "    %s resd 1\n", identifiers[i]);
    }
    fprintf(output_file, "\n");
    
    // Text section with code
    fprintf(output_file, "section .text\n");
    fprintf(output_file, "    global _start\n\n");
    fprintf(output_file, "_start:\n");
    
    // Write the actual program code
    if (code_buffer) {
        fprintf(output_file, "%s", code_buffer);
        free(code_buffer);
    }
    
    // Exit code
    fprintf(output_file, "\n    ; Exit program\n");
    fprintf(output_file, "    mov eax, 1\n");
    fprintf(output_file, "    xor ebx, ebx\n");
    fprintf(output_file, "    int 0x80\n\n");
    
    // Helper functions
    fprintf(output_file, "print_num:\n");
    fprintf(output_file, "    ; Print number routine\n");
    fprintf(output_file, "    ret\n");
    
    fflush(output_file);
    fclose(output_file);
    
    printf("\n✓ Compilation successful!\n");
    printf("KEYWORDS: %d\n", keyword_count);
    printf("IDENTIFIERS: %d\n", identifier_count);
    
    return result;
}