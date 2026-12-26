-------------------------------------------------------------------------------------------------------------------------------------------
Addr_Offset	|	Register						Fields																								| Implementation Info 
-------------------------------------------------------------------------------------------------------------------------------------------
0x00			|	CNT_CTRL1					RESERVED[31:1], EN[0]																			|	R/Wr
0x04			|	CNT_PSC						PSC[15:0]																							|	R(active)/W(shadow)
0x08			|	CNT_TOP						TOP[31:0]																							|	R(active)/W(shadow)
0x0C			|	CNT_VAL						CNT_VALUE[31:0]																					|	R
0x10			|	CNT_STATUS					RESERVED[31:1], DIR[0]																			|	R

0x14			|	BRK_ENABLE[15:0]																													|	
0x18			|	BRK_SAFE_LEVEL[31:0]																												|
0x1C			|	BRK_STATUS_CLR[15:0]																												|	R/W1C
0x20			|	RESERVED																																|
0x24			|	RESERVED																																|
0x28			|	CNT_PWMOUT_INV																														|	R/W CH1_H_INV[1], CH1_L_INV[0]
																																							|  and so on, for all used channels
0x2C			|	CNT_CTRL2					DTR_FIELDS, Other Control Fields																|	Not Implemented

0x30			|	CMPR1							CMPR1_VAL[31:0]																					|	W(shadow)
0x34			|	CMPR2							CMPR2_VAL[31:0]																					|	W(shadow)
0x38			|	CMPR3							CMPR3_VAL[31:0]																					|	W(shadow)
0x3C			|	CMPR4							CMPR4_VAL[31:0]																					|	W(shadow)

0x40			|	CMPR5							CMPR5_VAL[31:0]																					|	W(shadow)
0x44			|	CMPR6							CMPR6_VAL[31:0]																					|	W(shadow)
0x48			|	CMPR7							CMPR7_VAL[31:0]																					|	W(shadow)
0x4C			|	CMPR8							CMPR8_VAL[31:0]																					|	W(shadow)

0x50			|	CMPR9							CMPR9_VAL[31:0]																					|	W(shadow)
0x54			|	CMPR10						CMPR10_VAL[31:0]																					|	W(shadow)
0x58			|	CMPR11						CMPR11_VAL[31:0]																					|	W(shadow)
0x5C			|	CMPR12						CMPR12_VAL[31:0]																					|	W(shadow)

0x60			|	CMPR13						CMPR13_VAL[31:0]																					|	W(shadow)
0x64			|	CMPR14						CMPR14_VAL[31:0]																					|	W(shadow)
0x68			|	CMPR15						CMPR15_VAL[31:0]																					|	W(shadow)
0x6C			|	CMPR16						CMPR16_VAL[31:0]																					|	W(shadow)

0x70			|	BRK_THRS4_1					BRK_THRS4[31:24], BRK_THRS3[23:16], BRK_THRS2[15:8], BRK_THRS1[7:0]				|	W
0x74			|	BRK_THRS8_5					BRK_THRS8[31:24], BRK_THRS7[23:16], BRK_THRS6[15:8], BRK_THRS5[7:0]				|	W
0x78			|	BRK_THRS12_9				BRK_THRS12[31:24], BRK_THRS11[23:16], BRK_THRS10[15:8], BRK_THRS9[7:0]			|	W
0x7C			|	BRK_THRS16_13				BRK_THRS16[31:24], BRK_THRS15[23:16], BRK_THRS14[15:8], BRK_THRS13[7:0]			|	W
-------------------------------------------------------------------------------------------------------------------------------------------
Ветка Work1.0

Планируется добавить предделитель счетчика а также, разделить синхронизацию доступа к регистрам
и логики работы счетчика.

