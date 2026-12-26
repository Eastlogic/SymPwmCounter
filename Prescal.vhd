library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.all;


entity Prescal is
generic (DIVIDER:positive:=50);
port
(
res:		in		std_logic;
clk: 		in 	std_logic;
clk_out:	out	std_logic
);
end Prescal;

--------------------------------------------------------------------------------
architecture Behavioral of Prescal is

signal	s_PscCnt:	unsigned(9 downto 0) := (others => '0');
signal	s_tick:		std_logic:='0';

begin
				
		process(res, clk)
		begin
		
		if (res = '0') then
		s_tick <= '0';
		s_PscCnt <=(others=>'0');
		
		elsif rising_edge(clk) then
		s_tick <= '0';
			
			if s_PscCnt = to_unsigned(DIVIDER - 1, s_PscCnt'length) then
			s_PscCnt <=(others=>'0');
			s_tick <= '1';					
			else
			s_PscCnt <= s_PscCnt+1;					
			end if;				
					
		end if;		
		end process;


clk_out <= s_tick;

end Behavioral;

