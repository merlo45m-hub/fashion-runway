from typing import Optional
from uuid import UUID
from app.config import settings
from supabase import create_client


class CreditManager:
    def __init__(self):
        self.supabase = create_client(settings.supabase_url, settings.supabase_service_role_key)

    async def check_and_reserve(self, job_id: UUID, credits: int, user_id: Optional[str] = None) -> bool:
        if user_id:
            response = self.supabase.table("user_credits").select("balance").eq("user_id", user_id).execute()
            if response.data:
                balance = response.data[0]["balance"]
                if balance >= credits:
                    self.supabase.table("user_credits").update({
                        "balance": balance - credits,
                    }).eq("user_id", user_id).execute()

                    self.supabase.table("credit_transactions").insert({
                        "user_id": user_id,
                        "job_id": str(job_id),
                        "amount": -credits,
                        "type": "generation",
                    }).execute()
                    return True
                return False

        return True

    async def add_credits(self, user_id: str, amount: int, transaction_id: str) -> None:
        response = self.supabase.table("user_credits").select("balance").eq("user_id", user_id).execute()
        if response.data:
            balance = response.data[0]["balance"]
            self.supabase.table("user_credits").update({
                "balance": balance + amount,
            }).eq("user_id", user_id).execute()
        else:
            self.supabase.table("user_credits").insert({
                "user_id": user_id,
                "balance": amount,
            }).execute()

        self.supabase.table("credit_transactions").insert({
            "user_id": user_id,
            "transaction_id": transaction_id,
            "amount": amount,
            "type": "purchase",
        }).execute()

    async def get_balance(self, user_id: str) -> int:
        response = self.supabase.table("user_credits").select("balance").eq("user_id", user_id).execute()
        if response.data:
            return response.data[0]["balance"]
        return 0


_credit_manager: Optional[CreditManager] = None


def get_credit_manager() -> CreditManager:
    global _credit_manager
    if _credit_manager is None:
        _credit_manager = CreditManager()
    return _credit_manager