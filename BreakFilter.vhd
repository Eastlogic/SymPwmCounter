library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.std_logic_unsigned.all;
use IEEE.numeric_std.all;

entity BreakFilter is

generic(
			FltWidth:   integer := 16;		-- Разрядность счетчика фильтра
			FltDefault: integer := 100		-- Число тактов clk для подтверждения смены состояния
		 );

port(
		clk:          in  std_logic;
		res:          in  std_logic;
		BreakIn:   	  in  std_logic;		-- Вход Break
		BreakFiltOut: out std_logic		-- Выход Break после фильтра
		);			
			
end BreakFilter;

architecture Behavioral of BreakFilter is

constant MAX_FLT_VAL : integer := (2 ** FltWidth) - 1;
constant FLT_TARGET  : unsigned(FltWidth-1 downto 0) := to_unsigned(FltDefault, FltWidth);

-- Цепочка синхронизации входа BreakIn в домене clk
signal s_sync_ff1 : std_logic := '0';
signal s_sync_ff2 : std_logic := '0';

-- Счетчик стабильных тактов и внутреннее состояние выхода
signal s_flt_cnt  : unsigned(FltWidth-1 downto 0) := (others => '0');
signal s_flt_out  : std_logic := '0';

begin

-- Проверка корректности уставки по умолчанию относительно разрядности
assert (FltDefault >= 0 and FltDefault <= MAX_FLT_VAL)
report "BreakFilter: FltDefault exceeds maximum value for given FltWidth"
severity failure;


	process(res, clk)
	begin
		if res = '0' then
		s_sync_ff1 <= '0';
		s_sync_ff2 <= '0';
		s_flt_cnt  <= (others => '0');
		s_flt_out  <= '0';

		elsif rising_edge(clk) then
		-- 1. Двухтриггерная синхронизация внешнего сигнала
		s_sync_ff1 <= BreakIn;
		s_sync_ff2 <= s_sync_ff1;

			-- 2. Сравнение синхронизированного входа с текущим выходом фильтра
			if s_sync_ff2 = s_flt_out then
			-- Состояние уже совпадает с выходом: счетчик помех сбрасываем
			s_flt_cnt <= (others => '0');

			else
				-- Вход отличается от текущего выхода: проверяем достижение порога
				if FLT_TARGET = 0 then
				-- Нулевая задержка: переключаем выход на следующем такте
				s_flt_out <= s_sync_ff2;
				s_flt_cnt <= (others => '0');

				elsif s_flt_cnt >= (FLT_TARGET - 1) then
				-- Набрали требуемое число тактов удержания
				s_flt_out <= s_sync_ff2;
				s_flt_cnt <= (others => '0');

				else
				-- Продолжаем отсчет стабильных тактов
				s_flt_cnt <= s_flt_cnt + 1;
                end if;
            end if;
        end if;
    end process;

    BreakFiltOut <= s_flt_out;

end Behavioral;

